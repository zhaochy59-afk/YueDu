package ohos_app_cangjie_entry

import kit.PerformanceAnalysisKit.*

import std.collection.*
import std.net.*

class User {
    var isAdmin: Bool = false
    var id: Int64 = 0
    var username: String = ""

    init() {}

    init(id: Int64, username: String) {
        this.id = id
        this.username = username
    }
}

class Comment {
    var id: Int64 = 0
    var novelId: Int64 = 0
    var username: String = ""
    var content: String = ""
    var createdAt: String = ""

    init() {}

    init(id: Int64, novelId: Int64, username: String, content: String, createdAt: String) {
        this.id = id
        this.novelId = novelId
        this.username = username
        this.content = content
        this.createdAt = createdAt
    }
}

class ShelfItem {
    var novelId: Int64 = 0
    var createdAt: String = ""

    init() {}

    init(novelId: Int64, createdAt: String) {
        this.novelId = novelId
        this.createdAt = createdAt
    }
}

class AuthResponse {
    var token: String = ""
    var user: User = User()

    init() {}
}

class Novel {
    var id: Int64 = 0
    var title: String = ""
    var author: String = ""
    var category: String = ""
    var wordCount: Int64 = 0
    var coverStart: String = "#667eea"
    var coverEnd: String = "#764ba2"
    var desc: String = ""

    init(id: Int64, title: String, author: String, category: String, wordCount: Int64,
         coverStart: String, coverEnd: String, desc: String) {
        this.id = id
        this.title = title
        this.author = author
        this.category = category
        this.wordCount = wordCount
        this.coverStart = coverStart
        this.coverEnd = coverEnd
        this.desc = desc
    }
}

class RecentStore {
    static var recentList: ArrayList<Novel> = ArrayList()
    static let maxCount: Int64 = 20

    public static func add(novel: Novel): Unit {
        let updated: ArrayList<Novel> = ArrayList()
        updated.add(novel)
        for (old in RecentStore.recentList) {
            if (old.id != novel.id) {
                updated.add(old)
            }
        }
        while (updated.size > RecentStore.maxCount) {
            updated.remove((updated.size - 1)..updated.size)
        }
        RecentStore.recentList = updated
    }


    public static func retain(available: Array<Novel>): Unit {
        let updated = ArrayList<Novel>()

        for (old in RecentStore.recentList) {
            for (novel in available) {
                if (old.id == novel.id) {
                    updated.add(old)
                    break
                }
            }
        }

        RecentStore.recentList = updated
    }

    public static func toArray(): Array<Novel> {
        return RecentStore.recentList.toArray()
    }
}

class NovelParser {
    static let startMarker: String = "const NOVELS = ["
    static let endMarker: String = "];"

    public static func parse(text: String): Array<Novel> {
        let result: ArrayList<Novel> = ArrayList()
        match (text.indexOf(NovelParser.startMarker)) {
            case None => return result.toArray()
            case Some(start) =>
                let cursor = start + NovelParser.startMarker.size
                let endPos = text.indexOf(NovelParser.endMarker, cursor)
                let sliceEnd = match (endPos) {
                    case Some(e) => e
                    case None => text.size
                }
                let body = text[cursor..sliceEnd]
                for (line in body.lines()) {
                    let trimmed = line.trimStart(" \t\r").trimEnd(" \t\r")
                    if (trimmed.startsWith("{") && (trimmed.endsWith("}") || trimmed.endsWith("},"))) {
                        let novel = NovelParser.parseLine(trimmed)
                        if (novel.id > 0) {
                            result.add(novel)
                        }
                    }
                }
                return result.toArray()
        }
    }

    public static func parseHttpResponse(text: String): Array<Novel> {
        var body = text
        let sep = "\r\n\r\n"
        match (text.indexOf(sep)) {
            case Some(idx) =>
                body = text[(idx + sep.size)..text.size]
            case None =>
                body = text
        }
        return NovelParser.parse(body)
    }

    public static func digitValue(ch: Rune): Option<Int64> {
        let digits = "0123456789"
        match (digits.indexOf(ch.toString())) {
            case Some(pos) => return Some(pos)
            case None => return None
        }
    }

    private static func extractString(line: String, key: String): String {
        match (line.indexOf(key)) {
            case None => return ""
            case Some(k) =>
                let rest = line[(k + key.size)..line.size]
                match (rest.indexOf("\"")) {
                    case None => return ""
                    case Some(q1) =>
                        match (rest.indexOf("\"", q1 + 1)) {
                            case None => return ""
                            case Some(q2) => return rest[(q1 + 1)..q2]
                        }
                }
        }
    }

    private static func extractInt(line: String, key: String): Int64 {
        match (line.indexOf(key)) {
            case None => return 0
            case Some(k) =>
                let rest = line[(k + key.size)..line.size]
                var i = 0
                let runes = rest.toRuneArray()
                let n = runes.size
                while (i < n) {
                    let ch = runes[i]
                    match (NovelParser.digitValue(ch)) {
                        case Some(digit) =>
                            var value: Int64 = digit
                            i += 1
                            while (i < n) {
                                let ch2 = runes[i]
                                match (NovelParser.digitValue(ch2)) {
                                    case Some(d) =>
                                        value = value * 10 + d
                                        i += 1
                                    case None => break
                                }
                            }
                            return value
                        case None => i += 1
                    }
                }
                return 0
        }
    }

    private static func extractColors(line: String, key: String): (String, String) {
        match (line.indexOf(key)) {
            case None => return ("#667eea", "#764ba2")
            case Some(k) =>
                match (line.indexOf("#", k)) {
                    case None => return ("#667eea", "#764ba2")
                    case Some(h1) =>
                        match (line.indexOf(",", h1)) {
                            case None => return ("#667eea", "#764ba2")
                            case Some(comma) =>
                                let c1 = line[h1..comma]
                                match (line.indexOf("#", comma)) {
                                    case None => return (c1, "#764ba2")
                                    case Some(h2) =>
                                        match (line.indexOf("]", comma)) {
                                            case None => return (c1, "#764ba2")
                                            case Some(end) =>
                                                let c2 = line[h2..end]
                                                return (c1, c2)
                                        }
                                }
                        }
                }
        }
    }

    private static func parseLine(line: String): Novel {
        let (coverStart, coverEnd) = NovelParser.extractColors(line, "cover:")
        let n = Novel(
            NovelParser.extractInt(line, "id:"),
            NovelParser.extractString(line, "title:"),
            NovelParser.extractString(line, "author:"),
            NovelParser.extractString(line, "category:"),
            NovelParser.extractInt(line, "wordCount:"),
            coverStart,
            coverEnd,
            NovelParser.extractString(line, "desc:")
        )
        return n
    }
}

class JsonUtil {
    private static func unescape(s: String): String {
        var out = ""
        var i: Int64 = 0
        let r = s.toRuneArray()
        let n = r.size
        while (i < n) {
            let c = r[i]
            if (c.toString() == "\\") {
                if (i + 1 < n) {
                    let nc = r[i + 1].toString()
                    if (nc == "\"") { out = out + "\""; i += 2; continue }
                    if (nc == "\\") { out = out + "\\"; i += 2; continue }
                    if (nc == "/") { out = out + "/"; i += 2; continue }
                    if (nc == "b") { out = out + "\b"; i += 2; continue }
                    if (nc == "f") { out = out + "\f"; i += 2; continue }
                    if (nc == "n") { out = out + "\n"; i += 2; continue }
                    if (nc == "r") { out = out + "\r"; i += 2; continue }
                    if (nc == "t") { out = out + "\t"; i += 2; continue }
                    i += 2; continue
                }
            }
            out = out + c.toString()
            i += 1
        }
        return out
    }

    public static func extractString(json: String, key: String): String {
        match (json.indexOf("\"" + key + "\"")) {
            case None => return ""
            case Some(k) =>
                let rest = json[(k + 1 + key.size + 1)..json.size]
                match (rest.indexOf(":")) {
                    case None => return ""
                    case Some(col) =>
                        let rest2 = rest[(col + 1)..rest.size]
                        let rs = rest2.trimStart(" \t\r\n")
                        match (rs.indexOf("\"")) {
                            case None => return ""
                            case Some(q1) =>
                                match (rs.indexOf("\"", q1 + 1)) {
                                    case None => return ""
                                    case Some(q2) => return JsonUtil.unescape(rs[(q1 + 1)..q2])
                                }
                        }
                }
        }
    }

    public static func extractInt(json: String, key: String): Int64 {
        match (json.indexOf("\"" + key + "\"")) {
            case None => return 0
            case Some(k) =>
                let rest = json[(k + 1 + key.size + 1)..json.size]
                match (rest.indexOf(":")) {
                    case None => return 0
                    case Some(col) =>
                        let rest2 = rest[(col + 1)..rest.size]
                        let rs = rest2.trimStart(" \t\r\n")
                        var num: Int64 = 0
                        var neg = false
                        var i: Int64 = 0
                        let r = rs.toRuneArray()
                        if (r.size > 0 && r[0].toString() == "-") {
                            neg = true
                            i = 1
                        }
                        while (i < r.size) {
                            let c = r[i].toString()
                            if (c >= "0" && c <= "9") {
                                match (NovelParser.digitValue(r[i])) {
                                    case Some(d) => num = num * 10 + d
                                    case None => break
                                }
                                i += 1
                            } else {
                                break
                            }
                        }
                        if (neg) { num = -num }
                        return num
                }
        }
    }

    public static func extractBool(json: String, key: String): Bool {
        match (json.indexOf("\"" + key + "\"")) {
            case None => return false
            case Some(k) =>
                let rest = json[(k + 1 + key.size + 1)..json.size]
                match (rest.indexOf(":")) {
                    case None => return false
                    case Some(col) =>
                        let rs = rest[(col + 1)..rest.size].trimStart(" \t\r\n")
                        if (rs.startsWith("true")) { return true }
                        return false
                }
        }
    }
}

class AuthStore {
    public static var token: String = ""
    public static var userId: Int64 = 0
    public static var username: String = ""
    public static var isLoggedIn: Bool = false

    public static func setUser(tokenStr: String, id: Int64, name: String): Unit {
        AuthStore.token = tokenStr
        AuthStore.userId = id
        AuthStore.username = name
        AuthStore.isLoggedIn = (tokenStr.size > 0)
    }

    public static func clear(): Unit {
        AuthStore.token = ""
        AuthStore.userId = 0
        AuthStore.username = ""
        AuthStore.isLoggedIn = false
    }
}

class HttpResponse {
    var statusCode: Int64 = 0
    var body: String = ""
    var headers: String = ""

    init(statusCode: Int64, headers: String, body: String) {
        this.statusCode = statusCode
        this.headers = headers
        this.body = body
    }
}

class FormatUtil {
    public static func formatWordCount(count: Int64): String {
        if (count >= 10000) {
            let wan = count / 10000
            let rem = count % 10000
            if (rem == 0) {
                return "${wan}万字"
            }
            let tenth = (rem * 10) / 10000
            return "${wan}.${tenth}万字"
        }
        return "${count}字"
    }

    private static func hexDigitValue(ch: Rune): Option<Int64> {
        let hex = "0123456789abcdef"
        let lower = ch.toString().toAsciiLower()
        match (hex.indexOf(lower)) {
            case Some(pos) => return Some(pos)
            case None => return None
        }
    }

    public static func hexToArgb(hex: String): UInt32 {
        var s = hex.removePrefix("#")
        if (s.size == 0) {
            return 0xFF667EEA
        }
        var value: Int64 = 0
        var runes = s.toRuneArray()
        var i = 0
        let n = runes.size
        while (i < n) {
            match (FormatUtil.hexDigitValue(runes[i])) {
                case Some(d) =>
                    value = value * 16 + d
                    i += 1
                case None => break
            }
        }
        let r = (value >> 16) & 0xFF
        let g = (value >> 8) & 0xFF
        let b = value & 0xFF
        let argb = (0xFF << 24) | (r << 16) | (g << 8) | b
        return UInt32(argb)
    }
}

class ReaderChapter {
    var chapterNo: Int64
    var title: String

    init(chapterNo: Int64, title: String) {
        this.chapterNo = chapterNo
        this.title = title
    }
}

class AiKnowledgeStatus {
    let status: String
    let completed: Int64
    let total: Int64
    init(status: String, completed: Int64, total: Int64) {
        this.status = status
        this.completed = completed
        this.total = total
    }
}

class NovelApi {
    public static let baseUrl: String = "http://172.27.111.253/:3000"
    public static let baseHost: String = "172.27.111.253"
    public static let basePort: UInt16 = 3000

    public static func fetchAllNovels(): Array<Novel> {
        let root = publicJson(
            "/api/novels",
            "novels",
            true
        )
        let rows = root.get("novels").getOrThrow().asArray()
        let result = ArrayList<Novel>()
        for (i in 0..rows.size()) {
            let row = rows.at(i).asObject()
            result.add(Novel(
                jsonOptInt(row, "id", 0),
                jsonOptString(row, "title", ""),
                jsonOptString(row, "author", ""),
                jsonOptString(row, "category", "古典小说"),
                jsonOptInt(row, "wordCount", 0),
                jsonOptString(row, "coverStart", "#667eea"),
                jsonOptString(row, "coverEnd", "#764ba2"),
                jsonOptString(row, "desc", "")))
        }
        return result.toArray()
    }

    public static func listChapters(novelId: Int64): Array<ReaderChapter> {
        let root = publicJson(
            "/api/novels/${novelId}/chapters",
            "chapters",
            true
        )
        let rows = root.get("chapters").getOrThrow().asArray()
        let result = ArrayList<ReaderChapter>()
        for (i in 0..rows.size()) {
            let row = rows.at(i).asObject()
            result.add(ReaderChapter(jsonOptInt(row, "chapterNo", 0),
                jsonOptString(row, "title", "")))
        }
        return result.toArray()
    }

    // Reader Cache V1

    private static func decodePublicJson(
        body: String,
        field: String
    ): JsonNode {

        let root = parseJson(
            body.toArray()
        ).asObject()

        let value = root.get(field).getOrThrow()

        if (field == "content") {
            if (value.asString().size == 0) {
                throw Exception("正文为空")
            }
        } else {
            value.asArray()
        }

        return root
    }

    private static func publicJson(
        path: String,
        field: String,
        metadata: Bool
    ): JsonNode {

        // 正文采用缓存优先策略
        if (!metadata) {

            let cached = ReaderDiskCache.get(
                path, false, true
            )

            if (cached.size > 0) {
                try {
                    let root = decodePublicJson(
                        cached, field
                    )

                    Hilog.info(0, "ReaderCache", "[ReaderCache] HIT " + path
                    )

                    return root

                } catch (e: Exception) {}
            }
        }

        Hilog.info(0, "ReaderCache", "[ReaderCache] NETWORK " + path)

        try {
            let resp = doGet(path, false)

            if (resp.statusCode != 200) {
                throw Exception("网络请求失败")
            }

            let root = decodePublicJson(
                resp.body, field
            )

            ReaderDiskCache.put(
                path,
                resp.body,
                metadata
            )

            return root

        } catch (e: Exception) {

            // 书籍列表、章节目录网络失败时
            // 使用上次保存的本地数据
            if (metadata) {
                let cached = ReaderDiskCache.get(
                    path, true, true
                )

                if (cached.size > 0) {

                    Hilog.info(0, "ReaderCache", "[ReaderCache] OFFLINE " + path
                    )

                    return decodePublicJson(
                        cached, field
                    )
                }
            }

            throw Exception("网络不可用且没有有效缓存")
        }
    }

    public static func readChapter(
        novelId: Int64,
        chapterNo: Int64
    ): String {

        let root = publicJson(
            "/api/novels/${novelId}/chapters/${chapterNo}",
            "content",
            false
        )

        return root.get("content")
            .getOrThrow().asString()
    }

    public static func prefetchChapter(
        novelId: Int64,
        chapterNo: Int64
    ): Unit {

        if (chapterNo <= 0) { return }

        spawn {
            => if (ReaderDiskCache.tryStartPrefetch()) {

                try {
                    let path =
                        "/api/novels/${novelId}/chapters/${chapterNo}"

                    let cached = ReaderDiskCache.get(
                        path, false, false
                    )

                    // 已缓存则无需重复请求
                    if (cached.size == 0) {

                        Hilog.info(0, "ReaderCache", "[ReaderCache] PREFETCH " + path
                        )

                        let content = readChapter(
                            novelId, chapterNo
                        )
                    }

                } catch (e: Exception) {
                    // 预加载失败不影响当前阅读
                    Hilog.info(0, "ReaderCache", "[ReaderCache] Prefetch failed")

                } finally {
                    ReaderDiskCache.finishPrefetch()
                }
            }
        }
    }

    // Offline Progress V2

    // Device Local Progress V3
    public static func getReadingProgress(
        novelId: Int64
    ): (Int64, Float64) {

        let (chapter, ratio, pending) =
            ReaderLocalProgress.load(1, novelId)

        Hilog.info(0, "ReaderCache",
            "LOCAL PROGRESS LOAD book=${novelId} chapter=${chapter} ratio=${ratio}")

        return (chapter, ratio)
    }

    public static func saveReadingProgress(
        novelId: Int64,
        chapterNo: Int64,
        ratio: Float64
    ): Int64 {

        let saved = ReaderLocalProgress.save(
            1,
            novelId,
            chapterNo,
            ratio,
            false
        )

        Hilog.info(0, "ReaderCache",
            "LOCAL PROGRESS SAVE book=${novelId} chapter=${chapterNo} ratio=${ratio} success=${saved}")

        if (saved) {
            return 202
        }

        return -1
    }

    // AI assistant adapter: longer read timeout only for AI requests.
    public static func askAi(novelId: Int64, question: String,
                             conversationId: String): AiChatReply {
        if (AuthStore.token.size == 0) {
            throw Exception("请先登录后再使用AI阅读助手")
        }
        let body = JsonNode.newObject()
        body.put("novelId", JsonNode.newInt(novelId))
        body.put("question", JsonNode.newString(question))
        if (conversationId.size > 0) {
            body.put("conversationId", JsonNode.newString(conversationId))
        }
        let resp = httpRequestWithTimeout(
            "POST", "/api/ai/chat", body.toText(), true, 300
        )
        if (resp.statusCode == -1 || resp.statusCode == 0) {
            throw Exception("AI请求超时或连接失败，请检查后端服务")
        }
        if (resp.statusCode == 401) {
            throw Exception("登录已过期，请返回我的页面重新登录")
        }
        if (resp.statusCode != 200) {
            var message = "AI服务请求失败（HTTP ${resp.statusCode}）"
            try {
                let errorRoot = parseJson(resp.body.toArray()).asObject()
                message = jsonOptString(errorRoot, "error", message)
            } catch (e: Exception) {}
            throw Exception(message)
        }
        let root = parseJson(resp.body.toArray()).asObject()
        let answer = root.get("answer").getOrThrow().asString()
        let nextId = root.get("conversationId").getOrThrow().asString()
        if (answer.size == 0 || nextId.size == 0) {
            throw Exception("AI服务返回了空回答或无效对话ID")
        }
        var sources = ""
        let chapters = root.get("sources").getOrThrow().asArray()
        for (i in 0..chapters.size()) {
            let chapter = chapters.at(i).asInt()
            if (i > 0) { sources = sources + "、" }
            sources = sources + "${chapter}"
        }
        return AiChatReply(answer, nextId, sources)
    }

    // AI Streaming V1
    public static func askAiStream(
        novelId: Int64,
        question: String,
        conversationId: String,
        onUpdate: (String, String, String) -> Unit
    ): AiChatReply {

        let token = AuthStore.token

        if (token.size == 0) {
            throw Exception("请先登录后再使用AI阅读助手")
        }

        let body = JsonNode.newObject()

        body.put("novelId", JsonNode.newInt(novelId))
        body.put("question", JsonNode.newString(question))

        if (conversationId.size > 0) {
            body.put(
                "conversationId",
                JsonNode.newString(conversationId)
            )
        }

        let payload = body.toText()

        var answer = ""
        var nextId = conversationId
        var sources = ""

        try (sock = TcpSocket(
            NovelApi.baseHost, NovelApi.basePort
        )) {

            sock.readTimeout = Duration.second * 300
            sock.connect(timeout: Duration.second * 5)

            var req = "POST /api/ai/chat/stream HTTP/1.0\r\n"
            req = req + "Host: ${NovelApi.baseHost}:${NovelApi.basePort}\r\n"
            req = req + "Connection: close\r\n"
            req = req + "Content-Type: application/json; charset=utf-8\r\n"
            req = req + "Authorization: Bearer ${token}\r\n"
            req = req + "Content-Length: ${payload.size}\r\n\r\n"
            req = req + payload

            sock.write(req.toArray())

            let buf = Array<Byte>(4096, repeat: 0)

            var pending = ArrayList<Byte>()

            var headersDone = false
            var firstLine = true

            var n = sock.read(buf)

            while (n > 0) {

                var changed = false

                for (i in 0..n) {

                    let b = buf[i]

                    // Wait for a complete NDJSON line.
                    if (b != 10) {
                        pending.add(b)
                        continue
                    }

                    let line = String.fromUtf8(
                        pending.toArray()
                    ).trimEnd("\r")

                    pending = ArrayList<Byte>()

                    // Parse HTTP headers.
                    if (!headersDone) {

                        if (firstLine) {
                            firstLine = false

                            if (line.startsWith("HTTP/1.1 401") ||
                                line.startsWith("HTTP/1.0 401")) {
                                throw Exception("登录已过期，请重新登录")
                            }

                            if (!line.startsWith("HTTP/1.1 200") &&
                                !line.startsWith("HTTP/1.0 200")) {
                                throw Exception("AI请求失败：" + line)
                            }

                        } else if (line.size == 0) {
                            headersDone = true

                        } else if (
                            line.startsWith("Transfer-Encoding:") ||
                            line.startsWith("transfer-encoding:")
                        ) {
                            throw Exception("不支持的HTTP传输编码")
                        }

                        continue
                    }

                    if (line.size == 0) {
                        continue
                    }

                    let event = parseJson(
                        line.toArray()
                    ).asObject()

                    let kind = jsonOptString(
                        event, "type", ""
                    )

                    if (kind == "start") {

                        nextId = jsonOptString(
                            event, "conversationId", nextId
                        )

                        changed = true

                    } else if (kind == "token") {

                        answer = answer + jsonOptString(
                            event, "content", ""
                        )

                        changed = true

                    } else if (kind == "sources") {

                        let chapters = event.get("chapters")
                            .getOrThrow().asArray()

                        sources = ""

                        for (j in 0..chapters.size()) {

                            let chapter = chapters.at(j).asInt()

                            if (j > 0) {
                                sources = sources + "、"
                            }

                            sources = sources + "${chapter}"
                        }

                        changed = true

                    } else if (kind == "done") {

                        nextId = jsonOptString(
                            event, "conversationId", nextId
                        )

                        if (answer.size == 0 ||
                            nextId.size == 0) {
                            throw Exception("AI返回了空回答或无效对话ID")
                        }

                        return AiChatReply(
                            answer, nextId, sources
                        )

                    } else if (kind == "error") {

                        throw Exception(
                            jsonOptString(
                                event,
                                "message",
                                "AI生成失败"
                            )
                        )
                    }
                }

                // Update UI once per socket read.
                if (changed) {
                    onUpdate(answer, nextId, sources)
                }

                n = sock.read(buf)
            }
        }

        throw Exception("AI连接提前结束，未收到完成消息")
    }

    // Shared management APIs. Authorization is always enforced by the server.
    private static func checkedManagementResponse(resp: HttpResponse): JsonNode {
        if (resp.statusCode <= 0) {
            throw Exception("请求超时或连接失败，请检查后端")
        }
        if (resp.statusCode == 401) {
            throw Exception("登录已过期，请重新登录")
        }
        if (resp.statusCode == 403) {
            throw Exception("没有操作权限")
        }
        if (resp.statusCode < 200 || resp.statusCode >= 300) {
            var message = "操作失败（HTTP ${resp.statusCode}）"
            try {
                let root = parseJson(resp.body.toArray()).asObject()
                message = jsonOptString(root, "error", message)
            } catch (e: Exception) {}
            throw Exception(message)
        }
        return parseJson(resp.body.toArray()).asObject()
    }

    public static func getKnowledgeStatus(novelId: Int64, start: Bool): AiKnowledgeStatus {
        let resp = if (start) {
            httpRequestWithTimeout("POST", "/api/ai/import/${novelId}", "{}", true, 600)
        } else {
            httpRequestWithTimeout("GET", "/api/ai/status/${novelId}", "", true, 20)
        }
        let root = checkedManagementResponse(resp)
        return AiKnowledgeStatus(
            jsonOptString(root, "status", "unknown"),
            jsonOptInt(root, "completedChapters", 0),
            jsonOptInt(root, "totalChapters", 0)
        )
    }

    private static func urlEncode(value: String): String {
        let hex = "0123456789ABCDEF".toArray()
        let result = ArrayList<Byte>()
        for (b in value.toArray()) {
            // Percent-encode UTF-8 bytes, including reserved characters.
            result.add(UInt8(37))
            result.add(hex[Int64(b) / 16])
            result.add(hex[Int64(b) % 16])
        }
        return String.fromUtf8(result.toArray())
    }

    // Byte-oriented request: usable by a future file picker without changing the API.
    public static func importTxt(title: String, author: String, bytes: Array<Byte>): (Int64, String) {
        let token = AuthStore.token
        if (token.size == 0) { throw Exception("请先登录") }
        if (bytes.size == 0 || bytes.size > 10485760) {
            throw Exception("正文不能为空或超过10MB")
        }
        let path = "/api/novels/import-txt?title=" + urlEncode(title) +
            "&author=" + urlEncode(author) + "&startAnalysis=true"
        var resp = HttpResponse(-1, "", "")
        try (sock = TcpSocket(NovelApi.baseHost, NovelApi.basePort)) {
            sock.readTimeout = Duration.second * 600
            sock.connect(timeout: Duration.second * 5)
            let header = "POST ${path} HTTP/1.0\r\n" +
                "Host: ${NovelApi.baseHost}:${NovelApi.basePort}\r\n" +
                "Connection: close\r\nContent-Type: application/octet-stream\r\n" +
                "Authorization: Bearer ${token}\r\nContent-Length: ${bytes.size}\r\n\r\n"
            sock.write(header.toArray())
            sock.write(bytes)
            let all = ArrayList<Byte>()
            let buf = Array<Byte>(4096, repeat: 0)
            var n = sock.read(buf)
            while (n > 0) {
                for (j in 0..n) { all.add(buf[j]) }
                n = sock.read(buf)
            }
            let text = String.fromUtf8(all.toArray())
            match (text.indexOf("\r\n\r\n")) {
                case Some(pos) =>
                    let headers = text[0..pos]
                    let body = text[(pos + 4)..text.size]
                    // HTTP/1.0 and HTTP/1.1 both have the status code at offset 9.
                    if (headers.size >= 12 && headers.startsWith("HTTP/1.")) {
                        let code = JsonUtil.extractInt("{\"c\":" + headers[9..12] + "}", "c")
                        resp = HttpResponse(code, headers, body)
                    }
                case None => ()
            }
        } catch (e: Exception) {
            throw Exception("导入连接失败或超时，请先刷新书库再重试")
        }
        let root = checkedManagementResponse(resp)
        let id = jsonOptInt(root, "novelId", 0)
        if (id <= 0) { throw Exception("未收到有效小说ID") }
        return (id, jsonOptString(root, "novelTitle", title))
    }

    public static func getAiSource(
        novelId: Int64,
        chapterKey: String
    ): (String, String, Int64) {

        let resp = httpRequestWithTimeout(
            "GET",
            "/api/ai/source/${novelId}/${chapterKey}",
            "",
            true,
            20
        )

        if (resp.statusCode == 401) {
            throw Exception("登录已过期，请重新登录")
        }

        if (resp.statusCode != 200) {
            var message = "原文加载失败，请检查后端服务"

            try {
                let errorRoot = parseJson(
                    resp.body.toArray()
                ).asObject()

                message = jsonOptString(
                    errorRoot, "error", message
                )
            } catch (e: Exception) {}

            throw Exception(message)
        }

        let root = parseJson(
            resp.body.toArray()
        ).asObject()

        let title = jsonOptString(root, "title", "")
        let content = jsonOptString(root, "content", "")
        let localChapter = jsonOptInt(
            root, "localChapter", 0
        )

        if (content.size == 0) {
            throw Exception("该章节暂无正文")
        }

        return (title, content, localChapter)
    }

    private static func httpRequest(method: String, path: String, bodyJson: String, needAuth: Bool): HttpResponse {
        return httpRequestWithTimeout(method, path, bodyJson, needAuth, 5)
    }

    private static func httpRequestWithTimeout(method: String, path: String,
        bodyJson: String, needAuth: Bool, readSeconds: Int64): HttpResponse {
        var result: HttpResponse = HttpResponse(-1, "", "")
        try (sock = TcpSocket(NovelApi.baseHost, NovelApi.basePort)) {
            sock.readTimeout = Duration.second * readSeconds
            sock.connect(timeout: Duration.second * 5)
            var req = "${method} ${path} HTTP/1.1\r\nHost: ${NovelApi.baseHost}:${NovelApi.basePort}\r\nConnection: close"
            if (bodyJson.size > 0) {
                req = req + "\r\nContent-Type: application/json"
                req = req + "\r\nContent-Length: ${bodyJson.size}"
            }
            if (needAuth && AuthStore.token.size > 0) {
                req = req + "\r\nAuthorization: Bearer ${AuthStore.token}"
            }
            req = req + "\r\n\r\n"
            if (bodyJson.size > 0) {
                req = req + bodyJson
            }
            sock.write(req.toArray())
            let all: ArrayList<Byte> = ArrayList()
            let buf = Array<Byte>(4096, repeat: 0)
            var n = sock.read(buf)
            while (n > 0) {
                var i: Int64 = 0
                while (i < n) {
                    all.add(buf[i])
                    i += 1
                }
                n = sock.read(buf)
            }
            let text = String.fromUtf8(all.toArray())
            match (text.indexOf("\r\n\r\n")) {
                case Some(idx) =>
                    let headers = text[0..idx]
                    let body = text[(idx + 4)..text.size]
                    var code: Int64 = 0
                    match (headers.indexOf("HTTP/1.1")) {
                        case Some(hs) =>
                            let restH = headers[(hs + 8)..headers.size].trimStart(" \t")
                            let sp = restH.indexOf(" ")
                            match (sp) {
                                case Some(s) => code = JsonUtil.extractInt("{\"c\":" + restH[0..s] + "}", "c")
                                case None => code = 0
                            }
                        case None => code = 0
                    }
                    result = HttpResponse(code, headers, body)
                case None => result = HttpResponse(0, "", text)
            }
        } catch (e: Exception) {
            result = HttpResponse(-1, "", "")
        }
        return result
    }

    private static func doPost(path: String, body: String, needAuth: Bool): HttpResponse {
        return httpRequest("POST", path, body, needAuth)
    }

    private static func doGet(path: String, needAuth: Bool): HttpResponse {
        return httpRequest("GET", path, "", needAuth)
    }

    private static func doDelete(path: String, needAuth: Bool): HttpResponse {
        return httpRequest("DELETE", path, "", needAuth)
    }

    public static func register(username: String, password: String): (Bool, String, User) {
        let safeUsername = escapeAuthJson(username)
        let safePassword = escapeAuthJson(password)
        let body = "{\"username\":\"${safeUsername}\",\"password\":\"${safePassword}\"}"
        let resp = doPost("/api/register", body, false)
        let error = JsonUtil.extractString(resp.body, "error")
        if (resp.statusCode != 200) {
            return (false, error, User())
        }
        let token = JsonUtil.extractString(resp.body, "token")
        let uid = JsonUtil.extractInt(resp.body, "id")
        let uname = JsonUtil.extractString(resp.body, "username")
        AuthStore.setUser(token, uid, uname)
        let user = User(uid, uname)
        user.isAdmin = JsonUtil.extractBool(resp.body, "isAdmin")
        return (true, "", user)
    }

    public static func login(username: String, password: String): (Bool, String, User) {
        let safeUsername = escapeAuthJson(username)
        let safePassword = escapeAuthJson(password)
        let body = "{\"username\":\"${safeUsername}\",\"password\":\"${safePassword}\"}"
        let resp = doPost("/api/login", body, false)
        let error = JsonUtil.extractString(resp.body, "error")
        if (resp.statusCode != 200) {
            return (false, error, User())
        }
        let token = JsonUtil.extractString(resp.body, "token")
        let uid = JsonUtil.extractInt(resp.body, "id")
        let uname = JsonUtil.extractString(resp.body, "username")
        AuthStore.setUser(token, uid, uname)
        let user = User(uid, uname)
        user.isAdmin = JsonUtil.extractBool(resp.body, "isAdmin")
        return (true, "", user)
    }

    public static func me(): (Bool, User) {
        let resp = doGet("/api/me", true)
        if (resp.statusCode != 200) {
            return (false, User())
        }
        let uid = JsonUtil.extractInt(resp.body, "id")
        let uname = JsonUtil.extractString(resp.body, "username")
        AuthStore.userId = uid
        AuthStore.username = uname
        AuthStore.isLoggedIn = true
        let user = User(uid, uname)
        user.isAdmin = JsonUtil.extractBool(resp.body, "isAdmin")
        return (true, user)
    }

    private static func escapeAuthJson(value: String): String {
        return value.replace("\\", "\\\\")
            .replace("\"", "\\\"")
            .replace("\r", "\\r")
            .replace("\n", "\\n")
            .replace("\t", "\\t")
    }

    public static func changePassword(oldPassword: String, newPassword: String): (Bool, String) {
        let oldValue = escapeAuthJson(oldPassword)
        let newValue = escapeAuthJson(newPassword)
        let body = "{\"oldPassword\":\"${oldValue}\",\"newPassword\":\"${newValue}\"}"
        let resp = doPost("/api/change-password", body, true)

        if (resp.statusCode != 200) {
            let err = JsonUtil.extractString(resp.body, "error")
            if (err.size > 0) {
                return (false, err)
            }
            return (false, "修改密码失败")
        }

        return (true, "")
    }

    public static func logout(): Unit {
        let _ = doPost("/api/logout", "", true)
        AuthStore.clear()
    }

    public static func listComments(novelId: Int64): Array<Comment> {
        let resp = doGet("/api/novels/${novelId}/comments", false)
        if (resp.statusCode != 200) { return [] }
        let body = resp.body
        var list: ArrayList<Comment> = ArrayList()
        var idx: Int64 = 0
        while (true) {
            match (body.indexOf("{", idx)) {
                case None => break
                case Some(i) =>
                    match (body.indexOf("}", i)) {
                        case None => break
                        case Some(j) =>
                            let item = body[(i + 1)..j]
                            let c = Comment(JsonUtil.extractInt(item, "id"), JsonUtil.extractInt(item, "novelId"),
                                JsonUtil.extractString(item, "username"), JsonUtil.extractString(item, "content"),
                                JsonUtil.extractString(item, "createdAt"))
                            list.add(c)
                            idx = j + 1
                    }
            }
            if (idx > body.size) { break }
        }
        return list.toArray()
    }

    public static func addComment(novelId: Int64, content: String): (Bool, String, Comment) {
        let c = content.replace("\"", "\\\"")
        let body = "{\"content\":\"${c}\"}"
        let resp = doPost("/api/novels/${novelId}/comments", body, true)
        let err = JsonUtil.extractString(resp.body, "error")
        if (resp.statusCode != 200) { return (false, err, Comment()) }
        let item = resp.body
        let nc = Comment(JsonUtil.extractInt(item, "id"), JsonUtil.extractInt(item, "novelId"),
            JsonUtil.extractString(item, "username"), JsonUtil.extractString(item, "content"),
            JsonUtil.extractString(item, "createdAt"))
        return (true, "", nc)
    }


    public static func deleteNovel(novelId: Int64): (Bool, String) {
        let resp = doDelete("/api/novels/${novelId}", true)

        if (resp.statusCode != 200) {
            let error = JsonUtil.extractString(resp.body, "error")

            if (error.size > 0) {
                return (false, error)
            }

            return (false, "删除失败，请检查网络或管理员权限")
        }

        ReaderDiskCache.invalidateNovel(novelId)

        return (true, "")
    }

    public static func deleteComment(commentId: Int64): (Bool, String) {
        let resp = doDelete("/api/comments/${commentId}", true)
        let err = JsonUtil.extractString(resp.body, "error")
        if (resp.statusCode != 200) { return (false, err) }
        return (true, "")
    }

    public static func listShelf(): Array<ShelfItem> {
        let resp = doGet("/api/bookshelf", true)
        if (resp.statusCode != 200) { return [] }
        let body = resp.body
        var list: ArrayList<ShelfItem> = ArrayList()
        var idx: Int64 = 0
        while (true) {
            match (body.indexOf("{", idx)) {
                case None => break
                case Some(i) =>
                    match (body.indexOf("}", i)) {
                        case None => break
                        case Some(j) =>
                            let item = body[(i + 1)..j]
                            let s = ShelfItem(JsonUtil.extractInt(item, "novelId"), JsonUtil.extractString(item, "createdAt"))
                            list.add(s)
                            idx = j + 1
                    }
            }
            if (idx > body.size) { break }
        }
        return list.toArray()
    }

    public static func addToShelf(novelId: Int64): Bool {
        let resp = doPost("/api/bookshelf/${novelId}", "", true)
        return (resp.statusCode == 200)
    }

    public static func removeFromShelf(novelId: Int64): Bool {
        let resp = doDelete("/api/bookshelf/${novelId}", true)
        return (resp.statusCode == 200)
    }
}