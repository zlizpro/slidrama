import Foundation
import SlidramaCore
import Network

/// Tiny LAN remote for presentations: serves a phone-friendly control page,
/// pairing page, JSON state and an SSE state stream on a local TCP port.
/// Phones pair once with a 6-digit code and keep a device token (localStorage).
final class RemoteControlServer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "dev.slidrama.remote")
    private let queueKey = DispatchSpecificKey<UInt8>()
    private var listener: NWListener?
    private var activeConnections: [ObjectIdentifier: NWConnection] = [:]
    private let maxConnections = 32
    private let port: UInt16

    // MARK: queue-confined state (only touched on `queue`)
    /// Current 6-digit pairing code shown on the Mac.
    private var pairingCode: String = ""
    /// Pairing code expiry (nil = never expires).
    private var pairingCodeExpiresAt: Date?
    private var pairingLimiter = PairingAttemptLimiter()
    /// Tokens of paired phones.
    private var trustedTokens: Set<String> = []
    /// Per-token role: presenter (default), prompter, audience.
    private var tokenRoles: [String: String] = [:]
    /// Called on `queue` when token roles change (for persistence).
    var onRolesChanged: (([String: String]) -> Void)?
    /// Called on `queue` when pairing adds a token (for Keychain persistence).
    var onTokensChanged: (([String]) -> Void)?

    // MARK: thread-safe state snapshot
    // Pushed from the main thread (AppModel) instead of pulling with
    // `DispatchQueue.main.sync` on the server queue — pulling could deadlock
    // against `stop()`'s `queue.sync` on the main thread.
    private let stateLock = NSLock()
    private var stateJSON: String = "{}"

    var actionHandler: ((String, [String: String]) -> Void)?

    /// Run `work` on the server queue (re-entrant safe).
    private func onQueue<T>(_ work: () throws -> T) rethrows -> T {
        if DispatchQueue.getSpecific(key: queueKey) != nil { return try work() }
        return try queue.sync(execute: work)
    }

    /// Update pairing code + expiry atomically (thread-safe).
    func setPairingCode(_ code: String, expiresAt: Date?) {
        onQueue {
            self.pairingCode = code
            self.pairingCodeExpiresAt = expiresAt
        }
    }

    func clearPairingExpiry() {
        onQueue { self.pairingCodeExpiresAt = nil }
    }

    func setTrustedTokens(_ tokens: Set<String>) {
        onQueue { self.trustedTokens = tokens }
    }

    func setRoles(_ roles: [String: String]) {
        onQueue { self.tokenRoles = roles }
    }

    func role(for token: String) -> String {
        onQueue { self.tokenRoles[token] ?? "presenter" }
    }

    /// Latest state JSON snapshot (safe from any thread).
    func updateState(_ json: String) {
        stateLock.lock()
        stateJSON = json
        stateLock.unlock()
    }

    private func currentState() -> String {
        stateLock.lock()
        defer { stateLock.unlock() }
        return stateJSON
    }

    init(port: UInt16 = 8765) {
        self.port = port
        queue.setSpecific(key: queueKey, value: 1)
    }

    func start() throws {
        try onQueue {
            self.listener?.cancel()
            self.listener = nil
            for (_, conn) in self.activeConnections { conn.cancel() }
            self.activeConnections.removeAll()
            let params = NWParameters.tcp
            params.allowLocalEndpointReuse = true
            let listener = try NWListener(using: params, on: NWEndpoint.Port(rawValue: self.port)!)
            listener.newConnectionHandler = { [weak self] conn in
                self?.handle(conn)
            }
            listener.stateUpdateHandler = { state in
                if case .failed = state { NSLog("Slidrama remote listener failed: \(state)") }
            }
            listener.start(queue: self.queue)
            self.listener = listener
        }
    }

    func stop() {
        onQueue {
            self.listener?.cancel()
            self.listener = nil
            for (_, conn) in self.activeConnections { conn.cancel() }
            self.activeConnections.removeAll()
        }
    }

    private func handle(_ conn: NWConnection) {
        guard activeConnections.count < maxConnections else {
            conn.cancel()
            return
        }
        let id = ObjectIdentifier(conn)
        activeConnections[id] = conn
        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled:
                self?.activeConnections.removeValue(forKey: id)
            default:
                break
            }
        }
        conn.start(queue: queue)
        receive(on: conn, buffer: Data())
    }

    private func receive(on conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, _, _ in
            guard let self else { conn.cancel(); return }
            var buf = buffer
            if let data { buf.append(data) }
            if buf.count < 16384, !buf.contains(Data("\r\n\r\n".utf8)), data != nil {
                self.receive(on: conn, buffer: buf)
                return
            }
            let text = String(decoding: buf, as: UTF8.self)
            let head = text.components(separatedBy: "\r\n\r\n").first ?? text
            let lines = head.components(separatedBy: "\r\n")
            let first = lines.first ?? ""
            let parts = first.split(separator: " ")
            let target = parts.count > 1 ? String(parts[1]) : "/"
            self.respond(target: target, headerLines: lines, conn: conn)
        }
    }

    private func queryParams(_ query: String) -> [String: String] {
        var out: [String: String] = [:]
        for pair in query.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let key = String(kv.first ?? "").removingPercentEncoding ?? String(kv.first ?? "")
            let val = kv.count > 1 ? (String(kv[1]).removingPercentEncoding ?? String(kv[1])) : ""
            out[key] = val
        }
        return out
    }

    private func normalizedRole(_ raw: String?) -> String {
        switch (raw ?? "").lowercased() {
        case "audience", "viewer": return "audience"
        case "prompter", "teleprompter": return "prompter"
        default: return "presenter"
        }
    }

    private func respond(target: String, headerLines: [String], conn: NWConnection) {
        let pieces = target.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let pathOnly = String(pieces.first ?? "/")
        let query = pieces.count > 1 ? String(pieces[1]) : ""
        let params = queryParams(query)
        var headers: [String: String] = [:]
        for line in headerLines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }

        if pathOnly == "/manifest.webmanifest" {
            let manifest = """
            {"name":"幕演 · 手机遥控","short_name":"幕演遥控","start_url":"/","display":"standalone","background_color":"#101114","theme_color":"#101114","icons":[{"src":"/icon.svg","sizes":"any","type":"image/svg+xml","purpose":"any maskable"}]}
            """
            send(status: "200 OK", body: manifest, contentType: "application/manifest+json", conn: conn)
            return
        }
        if pathOnly == "/icon.svg" {
            let icon = """
            <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512"><rect width="512" height="512" rx="112" fill="#101114"/><rect x="104" y="142" width="304" height="190" rx="24" fill="none" stroke="#0a84ff" stroke-width="28"/><path d="M188 392l68-60 68 60" fill="none" stroke="#0a84ff" stroke-width="28" stroke-linecap="round" stroke-linejoin="round"/></svg>
            """
            send(status: "200 OK", body: icon, contentType: "image/svg+xml", conn: conn)
            return
        }
        if pathOnly == "/" {
            send(html: RemoteControlServer.page, conn: conn)
            return
        }

        if pathOnly == "/api/pair" {
            let now = Date()
            if pairingLimiter.isLimited(now: now) {
                send(status: "429 Too Many Requests", body: "{\"error\":\"too_many_attempts\"}", contentType: "application/json", conn: conn)
                return
            }
            if RemotePairingPolicy.codeExpired(pairingCodeExpiresAt, now: now) {
                send(status: "403 Forbidden", body: "{\"error\":\"code_expired\"}", contentType: "application/json", conn: conn)
                return
            }
            guard let code = params["code"],
                  RemotePairingPolicy.isValidCode(code, expected: pairingCode, expiresAt: pairingCodeExpiresAt, now: now) else {
                pairingLimiter.recordFailure(now: now)
                send(status: "403 Forbidden", body: "{\"error\":\"invalid_code\"}", contentType: "application/json", conn: conn)
                return
            }
            let token = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            let role = normalizedRole(params["role"])
            tokenRoles[token] = role
            trustedTokens.insert(token)
            onTokensChanged?(Array(trustedTokens))
            onRolesChanged?(tokenRoles)
            let cookie = "\(RemoteControlServer.cookieName)=\(token); Path=/; HttpOnly; SameSite=Strict"
            send(status: "200 OK", body: "{\"token\":\"\(token)\",\"role\":\"\(role)\"}", contentType: "application/json", conn: conn,
                 extraHeaders: ["Set-Cookie": cookie])
            return
        }

        guard pathOnly.hasPrefix("/api/") else {
            send(status: "404 Not Found", body: "{}", contentType: "application/json", conn: conn)
            return
        }

        // Authorization: header or HttpOnly cookie only (never URL query).
        var token: String?
        if let h = headers["x-slidrama-token"], !h.isEmpty {
            token = h
        } else if let auth = headers["authorization"], auth.lowercased().hasPrefix("bearer ") {
            token = String(auth.dropFirst(7)).trimmingCharacters(in: .whitespaces)
        } else if let cookie = headers["cookie"] {
            let prefix = RemoteControlServer.cookieName + "="
            if let range = cookie.range(of: prefix) {
                let rest = cookie[range.upperBound...]
                token = String(rest.split(separator: ";").first ?? "").trimmingCharacters(in: .whitespaces)
            }
        }
        let authorized = token.map { trustedTokens.contains($0) } ?? false
        guard authorized else {
            send(status: "401 Unauthorized", body: "{\"error\":\"unauthorized\"}", contentType: "application/json", conn: conn)
            return
        }

        if pathOnly == "/api/events" {
            streamEvents(conn: conn)
            return
        }
        if pathOnly == "/api/switchrole" {
            let role = normalizedRole(params["role"])
            if let token {
                tokenRoles[token] = role
                onRolesChanged?(tokenRoles)
            }
            send(status: "200 OK", body: "{\"role\":\"\(role)\"}", contentType: "application/json", conn: conn)
            return
        }
        if pathOnly == "/api/rotate", let old = token {
            let newToken = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            let oldRole = tokenRoles.removeValue(forKey: old)
            if let oldRole { tokenRoles[newToken] = oldRole }
            trustedTokens.remove(old)
            trustedTokens.insert(newToken)
            onTokensChanged?(Array(trustedTokens))
            onRolesChanged?(tokenRoles)
            let cookie = "\(RemoteControlServer.cookieName)=\(newToken); Path=/; HttpOnly; SameSite=Strict"
            send(status: "200 OK", body: "{\"token\":\"\(newToken)\"}", contentType: "application/json", conn: conn,
                 extraHeaders: ["Set-Cookie": cookie])
            return
        }
        let action = String(pathOnly.dropFirst(5))
        if action != "state" {
            let role = token.flatMap { tokenRoles[$0] } ?? "presenter"
            let navigationOnly: Set<String> = ["next", "prev", "back", "stepnext", "stepprev", "slidenext", "slideprev", "jump", "up", "down", "start"]
            if role == "audience" || (role == "prompter" && !navigationOnly.contains(action)) {
                send(status: "403 Forbidden", body: "{\"error\":\"read_only\"}", contentType: "application/json", conn: conn)
                return
            }
            actionHandler?(action, params)
        }
        queue.asyncAfter(deadline: .now() + (action == "state" ? 0 : 0.08)) { [weak self] in
            guard let self else { conn.cancel(); return }
            guard self.activeConnections[ObjectIdentifier(conn)] != nil else { conn.cancel(); return }
            let json = self.currentState()
            self.send(status: "200 OK", body: json, contentType: "application/json", conn: conn)
        }
    }

    /// Server-Sent Events stream: pushes the latest snapshot every ~350ms.
    private func streamEvents(conn: NWConnection) {
        let header = "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nCache-Control: no-cache\r\nX-Content-Type-Options: nosniff\r\nConnection: keep-alive\r\n\r\n"
        conn.send(content: Data(header.utf8), completion: .contentProcessed { [weak self] error in
            if error != nil { conn.cancel(); return }
            self?.pumpEvents(conn: conn)
        })
    }

    private func pumpEvents(conn: NWConnection) {
        // Stop pumping once the connection is gone (closed, cancelled or
        // replaced) — otherwise the loop would keep firing forever.
        guard activeConnections[ObjectIdentifier(conn)] != nil else {
            conn.cancel()
            return
        }
        let payload = "data: \(currentState())\n\n"
        conn.send(content: Data(payload.utf8), completion: .contentProcessed { [weak self] error in
            if error != nil { conn.cancel(); return }
            guard let self else { conn.cancel(); return }
            self.queue.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self else { conn.cancel(); return }
                self.pumpEvents(conn: conn)
            }
        })
    }

    private func send(status: String, body: String, contentType: String, conn: NWConnection,
                      extraHeaders: [String: String] = [:]) {
        var head = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(Data(body.utf8).count)\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n"
        for (k, v) in extraHeaders { head += "\(k): \(v)\r\n" }
        send(response: head + "\r\n\(body)", conn: conn)
    }

    private func send(html: String, conn: NWConnection) {
        send(status: "200 OK", body: html, contentType: "text/html; charset=utf-8", conn: conn)
    }

    private func send(response: String, conn: NWConnection) {
        conn.send(content: Data(response.utf8), completion: .contentProcessed { _ in conn.cancel() })
    }

    static let cookieName = "slidrama_token"

    static let page = """
    <!doctype html><html lang="zh"><head><meta charset="utf-8">
    <meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover,user-scalable=no">
    <meta name="apple-mobile-web-app-capable" content="yes">
    <meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
    <meta name="apple-mobile-web-app-title" content="幕演遥控">
    <meta name="theme-color" content="#101114" media="(prefers-color-scheme: dark)">
    <meta name="theme-color" content="#f2f2f7" media="(prefers-color-scheme: light)">
    <link rel="manifest" href="/manifest.webmanifest">
    <link rel="apple-touch-icon" href="/icon.svg">
    <title>幕演 · 遥控</title>
    <style>
    :root{color-scheme:dark light;--bg:#101114;--card:#1c1c1e;--line:#333338;--text:#f5f5f7;--muted:#a1a1aa;--btn:#2c2c2e;--btn2:#3a3a3c;--accent:#0a84ff;--danger:#ff453a;--ok:#30d158;--warn:#ff9f0a;--note:#e5e5ea;--shadow:0 8px 24px rgba(0,0,0,.25)}
    @media (prefers-color-scheme:light){:root{--bg:#f2f2f7;--card:#fff;--line:#d9d9df;--text:#111114;--muted:#666a73;--btn:#e9e9ee;--btn2:#dcdce3;--note:#1c1c1e;--shadow:0 6px 18px rgba(0,0,0,.08)}}
    *{box-sizing:border-box}
    html,body{margin:0;min-height:100%;background:var(--bg);color:var(--text);font-family:-apple-system,system-ui,sans-serif;-webkit-text-size-adjust:100%}
    body{padding:calc(10px + env(safe-area-inset-top)) calc(12px + env(safe-area-inset-right)) calc(22px + env(safe-area-inset-bottom)) calc(12px + env(safe-area-inset-left));}
    button,input,select{font:inherit}
    button{appearance:none;border:0;border-radius:14px;background:var(--btn);color:var(--text);font-size:17px;font-weight:600;padding:16px 10px;min-height:64px;touch-action:manipulation;user-select:none;-webkit-user-select:none;box-shadow:none}
    button:active{background:var(--btn2);transform:scale(.985)}
    button.primary{background:var(--accent);color:#fff}.danger{background:var(--danger);color:#fff}
    .wide{grid-column:1/-1}.mini{font-size:13px;min-height:38px;padding:7px 11px;border-radius:10px;font-weight:600}
    .active{outline:2px solid var(--accent);}
    #pairView{display:none;max-width:380px;margin:48px auto;text-align:center}
    #pairView p{color:var(--muted);font-size:14px;line-height:1.55}
    #code{font-size:30px;letter-spacing:7px;text-align:center;width:230px;max-width:88vw;padding:13px;border-radius:14px;border:1px solid var(--line);background:var(--card);color:var(--text);margin:14px 0}
    #pairErr{color:var(--danger);min-height:20px;margin-top:10px;font-size:14px}
    #ctrl{display:none;max-width:560px;margin:0 auto}
    .topbar{display:flex;align-items:center;justify-content:space-between;gap:8px;margin-bottom:8px}
    .brand{font-size:17px;font-weight:700;letter-spacing:.2px}
    .topRight{display:flex;align-items:center;gap:6px}
    #clock{font-size:12px;color:var(--muted);font-variant-numeric:tabular-nums}
    .pill{font-size:11px;line-height:1;padding:4px 7px;border-radius:999px;background:var(--btn);color:var(--muted);white-space:nowrap}
    .pill.ok{color:var(--ok)}.pill.warn{color:var(--warn)}.pill.off{color:var(--danger)}
    .roles{display:flex;gap:6px;margin-bottom:10px}
    .roles button{flex:1;min-height:38px;font-size:13px;padding:8px 6px;border-radius:11px}
    .cols{display:grid;grid-template-columns:1fr;gap:12px}
    @media (min-width:760px){#ctrl{max-width:980px}.cols{grid-template-columns:1.05fr .95fr;align-items:start}.brand{font-size:19px}}
    .card{background:var(--card);border:1px solid var(--line);border-radius:18px;box-shadow:var(--shadow)}
    .stage{position:relative;padding:14px 14px 11px;margin-bottom:10px;touch-action:none;overflow:hidden}
    .stageTop{display:flex;justify-content:space-between;align-items:center;color:var(--muted);font-size:12px;margin-bottom:8px}
    .curTitle{font-size:19px;line-height:1.32;font-weight:700;min-height:28px;word-break:break-word;margin-bottom:8px}
    .nextRow{display:flex;gap:8px;align-items:baseline;border-top:1px solid var(--line);padding-top:8px}
    .nextLabel{font-size:11px;color:var(--muted);flex:none}
    .nextTitle{font-size:13px;color:var(--muted);line-height:1.35;overflow:hidden;display:-webkit-box;-webkit-line-clamp:2;-webkit-box-orient:vertical}
    .progress{height:3px;border-radius:3px;background:var(--btn);overflow:hidden;margin-top:10px}
    #progressBar{height:100%;width:0;background:var(--accent);transition:width .15s linear}
    .hint{font-size:10.5px;color:var(--muted);opacity:.8;margin-top:7px;text-align:center}
    .jumpbar{display:grid;grid-template-columns:38px 1fr auto 1.5fr;gap:6px;align-items:center;margin-bottom:10px}
    .jumpbar input,.jumpbar select{width:100%;min-height:38px;border-radius:10px;border:1px solid var(--line);background:var(--card);color:var(--text);padding:6px 9px;font-size:13px}
    .jumpbar button{min-height:38px;padding:7px 8px;font-size:15px}
    #startTalk{margin-bottom:10px}
    .grid{display:grid;grid-template-columns:1fr 1fr;gap:9px;margin-bottom:10px}
    .row3{display:grid;grid-template-columns:1fr 1fr 1fr;gap:7px;margin-bottom:10px}
    .row3 button{font-size:13px;min-height:46px;padding:8px 4px}
    .grid button{min-height:56px;font-size:15px;padding:12px 8px}
    #pad{touch-action:none;height:82px;border-radius:16px;background:var(--card);border:1px solid var(--line);display:flex;align-items:center;justify-content:center;color:var(--muted);font-size:13px;margin-bottom:10px;user-select:none;-webkit-user-select:none}
    #pad.active{background:rgba(10,132,255,.22);border-color:var(--accent);color:var(--text)}
    .notesHead{display:flex;justify-content:space-between;align-items:center;gap:8px;margin:2px 0 6px;font-size:13px;font-weight:600}
    .notesHead .tools{display:flex;gap:5px}
    #notesWrap{max-height:25vh;overflow-y:auto;background:var(--card);border:1px solid var(--line);border-radius:16px;padding:12px;-webkit-overflow-scrolling:touch}
    #notes{font-size:15px;line-height:1.5;white-space:pre-wrap;color:var(--note);min-height:24px}
    body.role-prompter #notesWrap{max-height:62vh;min-height:220px}
    body.role-prompter #notes{font-size:21px;line-height:1.55}
    body.role-audience .only-presenter,body.role-audience .only-navigation{display:none!important}
    body.role-prompter .only-presenter{display:none!important}
    body.clicker .only-presenter,body.clicker .jumpbar,body.clicker .roles,body.clicker #notesWrap,body.clicker .notesHead{display:none!important}
    body.clicker #navGroup{gap:16px}
    body.clicker #navGroup button.primary{font-size:23px;min-height:150px;border-radius:18px}
    body.clicker #compactNav{grid-template-columns:1fr;gap:12px}
    body.clicker #compactNav button:not(#toggleClicker){display:none!important}
    body.clicker #compactNav #toggleClicker{display:block!important}
    body.role-prompter .presenter-ctl{display:none!important}
    #morePanel{display:none;margin-bottom:10px}
    .moreToggle{width:100%;min-height:42px;font-size:13px;margin-bottom:8px;border-radius:11px}
    body.locked #lockable{pointer-events:none;opacity:.55;filter:grayscale(.35)}
    body.locked #stageHint{visibility:hidden}
    #toast{position:fixed;left:50%;bottom:calc(20px + env(safe-area-inset-bottom));transform:translateX(-50%);background:rgba(20,20,22,.92);color:#fff;padding:9px 14px;border-radius:999px;font-size:13px;z-index:50;opacity:0;transition:opacity .2s;pointer-events:none;max-width:90vw;text-align:center}
    #toast.show{opacity:1}
    #inkOverlay{position:fixed;inset:0;background:#fff;z-index:100;display:none;flex-direction:column;color:#111}
    .inkHead{display:flex;justify-content:space-between;align-items:center;padding:calc(10px + env(safe-area-inset-top)) 14px 10px;font-size:14px;font-weight:600;background:#fff;border-bottom:1px solid #e5e5e5}
    .inkHead button{min-height:38px;padding:7px 14px;background:#111;color:#fff}
    #inkPad{flex:1;width:100%;min-height:0;touch-action:none;background:#fff;display:block}
    .inkPalette{display:flex;gap:10px;align-items:center;justify-content:center;padding:10px 10px calc(12px + env(safe-area-inset-bottom));background:#fff;border-top:1px solid #e5e5e5}
    .swatch{width:34px;height:34px;min-height:34px;border-radius:50%;padding:0;border:2px solid transparent;flex:none}
    .swatch.active{outline:3px solid #0a84ff}.swatch[data-color="#ff3b30"]{background:#ff3b30}.swatch[data-color="#ffcc00"]{background:#ffcc00}.swatch[data-color="#0a84ff"]{background:#0a84ff}.swatch[data-color="#34c759"]{background:#34c759}.swatch[data-color="#111111"]{background:#111}
    .inkPalette .mini{min-height:34px;background:#f0f0f2;color:#111}
    </style></head><body class="role-presenter">
    <div id="pairView">
      <h1>配对幕演遥控</h1>
      <p>在 Mac 的「手机遥控」弹窗中查看 6 位配对码并输入：</p>
      <input id="code" inputmode="numeric" maxlength="6" placeholder="000000">
      <button class="primary wide" onclick="pair()">配对并连接</button>
      <div id="pairErr"></div>
    </div>
    <div id="ctrl">
      <div class="topbar">
        <div class="brand">幕演 · 手机遥控</div>
        <div class="topRight"><span id="clock"></span><span id="conn" class="pill">连接中</span><button id="lockBtn" class="mini" onclick="toggleLock()">🔓 锁定</button></div>
      </div>
      <div id="lockable">
        <div class="roles">
          <button class="role active" data-role="presenter" onclick="setRole('presenter')">遥控器</button>
          <button class="role" data-role="prompter" onclick="setRole('prompter')">提词器</button>
          <button class="role" data-role="audience" onclick="setRole('audience')">观众跟随</button>
        </div>
        <div class="cols">
          <div class="colMain">
            <div id="stage" class="card stage">
              <div class="stageTop"><span id="pageBadge">第 - / - 页</span></div>
              <div id="curTitle" class="curTitle">等待演示开始…</div>
              <div class="nextRow"><span class="nextLabel">下一页</span><span id="nextTitle" class="nextTitle">—</span></div>
              <div class="progress"><div id="progressBar"></div></div>
              <div id="stageHint" class="hint">轻点左右翻页 · 左右滑动切页</div>
            </div>
            <div class="jumpbar">
              <button class="mini" onclick="jumpBy(-1)" aria-label="上一页">‹</button>
              <input id="pageInput" inputmode="numeric" placeholder="页码" onchange="jumpInput()">
              <button class="mini" onclick="jumpInput()">跳转</button>
              <select id="outline" onchange="jumpOutline(this.value)"><option value="">大纲…</option></select>
            </div>
            <button id="startTalk" class="primary wide" onclick="act('start')" style="display:none;width:100%;min-height:58px">▶ 开始演讲</button>
            <div id="navGroup" class="grid only-navigation">
              <button class="primary" onclick="act('stepprev')">◀ 上一步</button>
              <button class="primary" onclick="act('stepnext')">下一步 ▶</button>
            </div>
            <div id="compactNav" class="row3 only-navigation">
              <button onclick="act('slideprev')">⇤ 上一页</button>
              <button onclick="act('slidenext')">下一页 ⇥</button>
              <button id="toggleClicker" class="presenter-ctl" onclick="toggleClicker()">🎛 Clicker</button>
            </div>
            <div class="row3 only-presenter">
              <button onclick="act('black')">黑屏 / 恢复</button>
              <button onclick="act('white')">白屏 / 恢复</button>
              <button onclick="act('freeze')">❄ 冻结 / 恢复</button>
            </div>
            <button id="moreBtn" class="moreToggle only-presenter" onclick="toggleMore()">⚙ 更多控制 ▾</button>
            <div id="morePanel" class="only-presenter">
              <div class="row3">
                <button onclick="act('zoomin')">🔍 放大</button>
                <button onclick="act('zoomout')">🔎 缩小</button>
                <button onclick="act('zoomreset')">1:1</button>
              </div>
              <div class="row3">
                <button onclick="askTimer()">⏲ 倒计时</button>
                <button onclick="act('timer')">⏯ 计时暂停/继续</button>
                <button onclick="toggleInkPad()">✍ 手机手写</button>
              </div>
              <div class="grid">
                <button onclick="act('whitecanvas')">白画布</button>
                <button onclick="act('back')">↩ 返回刚才页</button>
              </div>
              <div id="pad">☝ 按住拖动：远程激光指针 · 轻点停留 1.4 秒</div>
              <button id="endBtn" class="wide danger" style="width:100%;margin-bottom:10px" onclick="confirmEnd()">结束演讲</button>
            </div>
          </div>
          <div class="colSide">
            <div class="notesHead"><span>演讲备注</span>
              <div class="tools">
                <button class="mini" onclick="noteFont(-1)">A-</button>
                <button class="mini" onclick="noteFont(1)">A+</button>
                <button class="mini" id="autoScrollBtn" onclick="toggleAutoScroll()">自动滚动</button>
              </div>
            </div>
            <div id="notesWrap"><div id="notes">本页无备注</div></div>
          </div>
        </div>
      </div>
    </div>
    <div id="inkOverlay">
      <div class="inkHead"><span>手机手写 · 投到 Mac 白画布</span><button class="mini" onclick="toggleInkPad()">完成</button></div>
      <canvas id="inkPad"></canvas>
      <div class="inkPalette">
        <button class="swatch active" data-color="#ff3b30" onclick="inkColorPick(this)"></button>
        <button class="swatch" data-color="#ffcc00" onclick="inkColorPick(this)"></button>
        <button class="swatch" data-color="#0a84ff" onclick="inkColorPick(this)"></button>
        <button class="swatch" data-color="#34c759" onclick="inkColorPick(this)"></button>
        <button class="swatch" data-color="#111111" onclick="inkColorPick(this)"></button>
        <button class="mini" id="inkBrushBtn" onclick="inkBrushToggle()">细笔</button>
        <button class="mini" id="inkWidthBtn" onclick="inkWidthToggle()">4px</button>
      </div>
    </div>
    <div id="toast"></div>
    <script>
    var paired = localStorage.getItem('slidrama_paired') === '1';
    var K = new URLSearchParams(location.search).get('k') || '';
    var role = localStorage.getItem('slidrama_role') || 'presenter';
    if (role !== 'prompter' && role !== 'audience') role = 'presenter';
    var S = null, es = null, locked = false, autoScroll = false, scrollTimer = null, lastSlideKey = '', lastRemain = null;
    var noteFs = parseInt(localStorage.getItem('slidrama_noteFs') || '15', 10) || 15;
    var endArmed = false, endTimer = null, toastTimer = null;
    var wakeLock = null;
    function el(id){ return document.getElementById(id); }
    function toast(msg){ var t=el('toast'); t.textContent=msg; t.classList.add('show'); clearTimeout(toastTimer); toastTimer=setTimeout(function(){ t.classList.remove('show'); }, 1600); }
    function setConn(text, cls){ var c=el('conn'); c.textContent=text; c.className='pill '+(cls||''); }
    function buzz(pattern){ try{ if(navigator.vibrate) navigator.vibrate(pattern); }catch(e){} }
    function applyRole(){
      document.body.classList.remove('role-presenter','role-prompter','role-audience');
      document.body.classList.add('role-'+role);
      var bs=document.querySelectorAll('.role');
      for(var i=0;i<bs.length;i++){ bs[i].classList.toggle('active', bs[i].getAttribute('data-role')===role); }
      if(role==='audience'){ releaseWake(); stopAutoScroll(); } else { acquireWake(); }
    }
    function setRole(r){
      role=r; localStorage.setItem('slidrama_role', r); applyRole();
      if(paired){ fetch('/api/switchrole?role='+encodeURIComponent(r)).then(handleAuth).then(function(j){ if(j) poll(); }).catch(function(){}); }
    }
    function showPair(){
      el('ctrl').style.display='none'; el('pairView').style.display='block';
      if(es){ try{es.close();}catch(e){} es=null; }
      setConn('未配对','off');
    }
    function showControl(){
      el('pairView').style.display='none'; el('ctrl').style.display='block';
      applyRole(); connect(); acquireWake();
      fetch('/api/switchrole?role='+encodeURIComponent(role)).then(handleAuth).then(function(){ poll(); }).catch(function(){});
    }
    var moreOpen=false;
    function toggleMore(){
      moreOpen=!moreOpen;
      el('morePanel').style.display=moreOpen?'block':'none';
      el('moreBtn').textContent=moreOpen ? '⚙ 收起控制 ▴' : '⚙ 更多控制 ▾';
    }
    function toggleClicker(){
      var on=document.body.classList.toggle('clicker');
      el('toggleClicker').textContent=on ? '↩ 退出' : '🎛 Clicker';
    }
    function toggleLock(){
      locked=!locked; document.body.classList.toggle('locked', locked);
      el('lockBtn').textContent=locked ? '🔒 已锁定' : '🔓 锁定';
      if(locked) toast('已锁定，点右上角解锁');
    }
    function pairWith(code){
      return fetch('/api/pair?code='+encodeURIComponent(code)+'&role='+encodeURIComponent(role)).then(function(r){
        if(!r.ok) return r.json().catch(function(){return {};}).then(function(j){ throw new Error(j.error||'bad'); });
        return r.json();
      }).then(function(j){
        if(j && j.role){ role=j.role; localStorage.setItem('slidrama_role', role); }
        localStorage.setItem('slidrama_paired','1'); paired=true; showControl();
      });
    }
    function showPairErr(err){
      var msg=(err&&err.message==='code_expired')?'配对码已过期，请在 Mac 刷新手机遥控配对码':'配对码不正确，请重试';
      if(err&&err.message==='too_many_attempts') msg='尝试次数过多，请 1 分钟后再试';
      el('pairErr').textContent=msg;
    }
    function pair(){ el('pairErr').textContent=''; pairWith(el('code').value.trim()).catch(showPairErr); }
    function apiUrl(a){ return '/api/'+a; }
    function handleAuth(r){
      if(r.status===401){ localStorage.removeItem('slidrama_paired'); paired=false; showPair(); return null; }
      if(r.status===403){ toast('当前角色只能查看，请切换到遥控器'); return null; }
      return r.ok ? r.json() : null;
    }
    function cmd(a,q){
      var u=apiUrl(a)+(q ? ('?'+q) : '');
      return fetch(u).then(handleAuth).then(function(s){ if(s) show(s); return s; }).catch(function(){ setConn('重连中…','warn'); });
    }
    function act(a){ return cmd(a); }
    function poll(){ return fetch(apiUrl('state')).then(handleAuth).then(function(s){ if(s) show(s); }).catch(function(){ setConn('重连中…','warn'); }); }
    function connect(){
      if(es){ try{es.close();}catch(e){} es=null; }
      poll();
      try {
        es=new EventSource(apiUrl('events'));
        es.onopen=function(){ setConn('● 已连接','ok'); };
        es.onmessage=function(ev){ try{ show(JSON.parse(ev.data)); }catch(e){} };
        es.onerror=function(){ setConn('重连中…','warn'); };
      } catch(e){ setConn('重连中…','warn'); }
    }
    function fmt(sec){ sec=Math.max(0,sec|0); var m=Math.floor(sec/60); var s=sec%60; return (m<10?'0':'')+m+':'+(s<10?'0':'')+s; }
    function escapeHtml(x){ return String(x||'').replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;'); }
    function buildOutline(titles, cur){
      var sel=el('outline');
      if(!titles || !titles.length){ sel.disabled=true; sel.innerHTML='<option value="">大纲…</option>'; return; }
      sel.disabled=false;
      var sig=titles.length+':'+titles[0]+':'+titles[titles.length-1];
      if(sel.getAttribute('data-sig')!==sig){
        var html='';
        for(var i=0;i<titles.length;i++){ html+='<option value="'+i+'">'+(i+1)+'. '+escapeHtml(titles[i])+'</option>'; }
        sel.innerHTML=html; sel.setAttribute('data-sig',sig);
      }
      sel.value=String(cur);
    }
    function renderStage(s){
      var total=Math.max(1,s.total||1); var cur=Math.max(1,Math.min(s.slide||1,total));
      el('pageBadge').textContent='第 '+cur+' / '+total+' 页';
      el('curTitle').textContent=s.presenting ? (s.currentTitle||('第 '+cur+' 页')) : (s.hasDocument===false ? '请先在 Mac 打开文档' : '等待演讲开始…');
      el('nextTitle').textContent=s.presenting ? (s.nextTitle||'（已经是最后一页）') : '—';
      el('progressBar').style.width=(cur/total*100)+'%';
      buildOutline(s.titles||[], cur-1);
      if(document.activeElement!==el('pageInput')) el('pageInput').value=String(cur);
      el('pageInput').max=String(total);
    }
    function show(s){
      S=s;
      renderStage(s);
      var sb=el('startTalk');
      if(!s.presenting){
        sb.style.display=(s.hasDocument!==false)?'block':'none';
        var nt=el('notes');
        if(s.hasDocument===false){ nt.textContent='已连接 · 请先在 Mac 打开文档'; }
        else { nt.textContent='当前文档：'+(s.docTitle||'未命名')+String.fromCharCode(10)+'点击「开始演讲」或 Mac 上的开始演讲后自动进入控制界面。'; }
        lastRemain=null; el('notesWrap').scrollTop=0;
        return;
      }
      sb.style.display='none';
      renderNotes(s);
      updateTimerAlert(s);
    }
    function renderNotes(s){
      var nt=el('notes'); var raw=(s.notes||'');
      var key=String(s.slide||0)+':'+String(s.fragment||0);
      var slideKey=String(s.slide||0);
      if(slideKey!==lastSlideKey){ lastSlideKey=slideKey; el('notesWrap').scrollTop=0; }
      if(!raw){ nt.textContent='本页无备注'; return; }
      var start=0, cur=0, segs=[], idx;
      while((idx=raw.indexOf('[click',start))>=0){
        var close=raw.indexOf(']',idx); if(close<0) break;
        segs.push({step:cur,text:raw.slice(start,idx)});
        var marker=raw.slice(idx+6,close);
        if(marker.charAt(0)===':') cur=parseInt(marker.slice(1),10)||0; else cur++;
        start=close+1;
      }
      if(start===0){ nt.textContent=raw; return; }
      segs.push({step:cur,text:raw.slice(start)});
      var f=typeof s.fragment==='number'?s.fragment:0; var active=-1;
      for(var i=0;i<segs.length;i++){ if(segs[i].step<=f) active=i; }
      nt.innerHTML='';
      segs.forEach(function(seg,i){ var sp=document.createElement('span'); sp.textContent=seg.text; if(i===active){ sp.style.background='rgba(255,214,10,0.28)'; sp.style.borderRadius='4px'; } nt.appendChild(sp); });
    }
    function updateTimerAlert(s){
      var rem=null;
      if(s.timerMode==='countdown' && s.timerTarget>0){
        rem=s.timerTarget-(s.elapsed||0);
        if(s.timerRunning && rem>0 && lastRemain!==null){
          if(lastRemain>60 && rem<=60){ buzz([120,60,120]); toast('倒计时还剩 1 分钟'); }
          else if(lastRemain>300 && rem<=300){ buzz(80); toast('倒计时还剩 5 分钟'); }
        }
      }
      lastRemain=rem;
    }
    function setNotesFont(){ el('notes').style.fontSize=noteFs+'px'; localStorage.setItem('slidrama_noteFs', String(noteFs)); }
    function noteFont(d){ noteFs=Math.max(12,Math.min(30,noteFs+d)); setNotesFont(); }
    function stopAutoScroll(){ autoScroll=false; if(scrollTimer){ clearInterval(scrollTimer); scrollTimer=null; } if(el('autoScrollBtn')) el('autoScrollBtn').textContent='自动滚动'; }
    function startAutoScroll(){ stopAutoScroll(); autoScroll=true; el('autoScrollBtn').textContent='停止滚动'; scrollTimer=setInterval(function(){ var w=el('notesWrap'); if(w.scrollTop+w.clientHeight<w.scrollHeight-1) w.scrollTop+=1; },50); }
    function toggleAutoScroll(){ if(autoScroll) stopAutoScroll(); else startAutoScroll(); }
    function jumpToNum(n){ var max=(S&&S.total)?S.total:1; n=Math.max(1,Math.min(max,n|0)); cmd('jump','index='+(n-1)); }
    function jumpInput(){ var v=parseInt(el('pageInput').value,10); if(v>0) jumpToNum(v); }
    function jumpBy(d){ jumpToNum(((S&&S.slide)?S.slide:1)+d); }
    function jumpOutline(v){ if(v!=='') cmd('jump','index='+v); }
    function askTimer(){ var v=prompt('倒计时分钟数（1-180）','10'); if(v===null) return; var m=parseInt(v,10); if(m>0) cmd('settimer','minutes='+m); }
    function confirmEnd(){
      var b=el('endBtn');
      if(!endArmed){ endArmed=true; b.textContent='再点一次结束演讲'; endTimer=setTimeout(function(){ endArmed=false; b.textContent='结束演讲'; },3000); return; }
      clearTimeout(endTimer); endArmed=false; b.textContent='结束演讲'; act('end');
    }
    function acquireWake(){
      if(role==='audience') return;
      if(wakeLock) return;
      try { if(navigator.wakeLock && navigator.wakeLock.request){ navigator.wakeLock.request('screen').then(function(w){ wakeLock=w; w.addEventListener('release',function(){ wakeLock=null; }); }).catch(function(){}); } } catch(e){}
    }
    function releaseWake(){ if(wakeLock){ try{ wakeLock.release(); }catch(e){} wakeLock=null; } }
    document.addEventListener('visibilitychange', function(){
      if(document.visibilityState==='visible'){ acquireWake(); if(paired) poll(); }
    });
    (function(){
      var stage=el('stage'); var gsx=0,gsy=0,gst=0,gmoved=false;
      stage.addEventListener('pointerdown',function(ev){
        if(locked||role==='audience') return;
        gsx=ev.clientX; gsy=ev.clientY; gst=Date.now(); gmoved=false;
        try{ stage.setPointerCapture(ev.pointerId); }catch(e){}
      });
      stage.addEventListener('pointermove',function(ev){
        if(locked||role==='audience') return;
        if(Math.abs(ev.clientX-gsx)>12 || Math.abs(ev.clientY-gsy)>12) gmoved=true;
      });
      stage.addEventListener('pointerup',function(ev){
        if(locked||role==='audience') return;
        var dx=ev.clientX-gsx, dy=ev.clientY-gsy, dt=Date.now()-gst;
        if(!gmoved && dt<500){
          var r=stage.getBoundingClientRect(); var x=(ev.clientX-r.left)/Math.max(1,r.width);
          if(x<0.34){ act('stepprev'); } else if(x>0.66){ act('stepnext'); }
          return;
        }
        if(Math.abs(dx)>50 && Math.abs(dx)>Math.abs(dy)*1.3){
          if(dx<0) act('slidenext'); else act('slideprev');
        }
      });
      stage.addEventListener('pointercancel',function(){ gmoved=true; });
    })();
    var laserLast=null, laserMoved=false, laserHold=null, laserMoveAt=0;
    function laserSend(ev,on){
      if(!paired || !ev) return;
      var pad=el('pad'); var r=pad.getBoundingClientRect();
      var x=Math.max(0,Math.min(1,(ev.clientX-r.left)/Math.max(1,r.width)));
      var y=Math.max(0,Math.min(1,(ev.clientY-r.top)/Math.max(1,r.height)));
      fetch('/api/pointer?x='+x.toFixed(3)+'&y='+y.toFixed(3)+'&on='+(on?'1':'0')).then(handleAuth).catch(function(){});
    }
    (function(){
      var pad=el('pad'); if(!pad) return;
      pad.addEventListener('pointerdown',function(ev){
        if(locked||role==='audience') return;
        ev.preventDefault();
        if(laserHold){ clearTimeout(laserHold); laserHold=null; }
        laserMoved=false; laserLast=ev; pad.classList.add('active');
        try{ pad.setPointerCapture(ev.pointerId); }catch(e){}
        laserSend(ev,true);
      });
      pad.addEventListener('pointermove',function(ev){
        if(locked||role==='audience') return;
        if(!pad.classList.contains('active')) return;
        ev.preventDefault();
        if(laserLast && (Math.abs(ev.clientX-laserLast.clientX)>2 || Math.abs(ev.clientY-laserLast.clientY)>2)) laserMoved=true;
        var now=Date.now(); if(now-laserMoveAt<45) return; laserMoveAt=now; laserLast=ev; laserSend(ev,true);
      });
      function endLaser(ev){
        if(!pad.classList.contains('active')) return;
        pad.classList.remove('active');
        var e=ev||laserLast;
        if(!laserMoved && e){ laserHold=setTimeout(function(){ laserSend(e,false); }, 1400); }
        else if(e){ laserSend(e,false); }
      }
      pad.addEventListener('pointerup',endLaser);
      pad.addEventListener('pointercancel',endLaser);
      pad.addEventListener('pointerleave',function(ev){ if(pad.classList.contains('active')){ pad.classList.remove('active'); laserSend(ev,false); } });
    })();
    var inkOpen=false, inkColor='#ff3b30', inkW=4, inkBrush='pen', inkDrawing=false, inkPrev=null;
    function toggleInkPad(){
      inkOpen=!inkOpen; el('inkOverlay').style.display=inkOpen?'flex':'none';
      if(inkOpen){ if(S && !S.whiteCanvas && role==='presenter') act('whitecanvas'); setTimeout(resizeInk,60); }
      else { if(inkDrawing) finishStroke(); cmd('inkend'); }
    }
    function resizeInk(){
      var c=el('inkPad'); var r=c.getBoundingClientRect();
      var dpr=Math.min(2,window.devicePixelRatio||1);
      c.width=Math.max(1,Math.floor(r.width*dpr)); c.height=Math.max(1,Math.floor(r.height*dpr));
      var ctx=c.getContext('2d'); ctx.setTransform(dpr,0,0,dpr,0,0); ctx.lineCap='round'; ctx.lineJoin='round';
    }
    function inkPoint(ev){ var c=el('inkPad'); var r=c.getBoundingClientRect(); return {x:(ev.clientX-r.left)/Math.max(1,r.width), y:(ev.clientY-r.top)/Math.max(1,r.height), cx:ev.clientX-r.left, cy:ev.clientY-r.top}; }
    function inkStyle(ctx){ ctx.strokeStyle=inkColor; ctx.lineWidth=inkBrush==='highlighter'?Math.max(10,inkW*3):inkW; ctx.globalAlpha=inkBrush==='highlighter'?0.35:1; }
    function sendInkSeg(a,b){
      var q='x0='+a.x.toFixed(3)+'&y0='+a.y.toFixed(3)+'&x1='+b.x.toFixed(3)+'&y1='+b.y.toFixed(3)+'&color='+encodeURIComponent(inkColor)+'&width='+inkW+'&brush='+inkBrush;
      fetch('/api/inkseg?'+q).then(handleAuth).catch(function(){});
    }
    (function(){
      var c=el('inkPad'); if(!c) return;
      c.addEventListener('pointerdown',function(ev){
        if(locked||role!=='presenter') return;
        ev.preventDefault(); inkDrawing=true; inkPrev=inkPoint(ev);
        try{ c.setPointerCapture(ev.pointerId); }catch(e){}
      });
      c.addEventListener('pointermove',function(ev){
        if(!inkDrawing||!inkPrev) return;
        ev.preventDefault(); var p=inkPoint(ev); var ctx=c.getContext('2d');
        ctx.save(); inkStyle(ctx); ctx.beginPath(); ctx.moveTo(inkPrev.cx,inkPrev.cy); ctx.lineTo(p.cx,p.cy); ctx.stroke(); ctx.restore();
        sendInkSeg(inkPrev,p); inkPrev=p;
      });
      c.addEventListener('pointerup',function(ev){ if(inkDrawing) finishStroke(); });
      c.addEventListener('pointercancel',function(ev){ if(inkDrawing) finishStroke(); });
    })();
    function finishStroke(){ if(!inkDrawing) return; inkDrawing=false; inkPrev=null; cmd('inkend'); }
    function inkColorPick(btn){
      inkColor=btn.getAttribute('data-color')||'#ff3b30'; inkBrush='pen'; el('inkBrushBtn').textContent='细笔';
      var sw=document.querySelectorAll('.swatch'); for(var i=0;i<sw.length;i++) sw[i].classList.toggle('active', sw[i]===btn);
    }
    function inkBrushToggle(){ inkBrush=(inkBrush==='pen'?'highlighter':'pen'); el('inkBrushBtn').textContent=inkBrush==='pen'?'细笔':'荧光笔'; }
    function inkWidthToggle(){ inkW=(inkW===4?8:4); el('inkWidthBtn').textContent=inkW+'px'; }
    function clockTick(){ var d=new Date(); var h=String(d.getHours()); var m=String(d.getMinutes()); if(m.length<2)m='0'+m; el('clock').textContent=h+':'+m; }
    (function(){
      applyRole(); setNotesFont(); clockTick(); setInterval(clockTick, 1000);
      setInterval(function(){ if(paired && (!es || es.readyState!==1)) poll(); }, 1500);
      if(!paired && K){ pairWith(K).catch(function(err){ showPair(); showPairErr(err); }); }
      else if(paired){ showControl(); }
      else { showPair(); }
    })();
    </script></body></html>
    """
}
