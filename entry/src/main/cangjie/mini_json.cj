package ohos_app_cangjie_entry

import std.collection.ArrayList
import std.convert.*

// 轻量 JSON 实现（纯 std，无 native 依赖）
// 背景：stdx.encoding.json 1.1.0-beta.10（cjc 1.1.0-beta.10 预编译）在本机 6.1 运行时
// （cjc 1.1.3）上调用 JsonValue.kind() 会触发 libcangjie-runtime native 崩溃，
// 故本模块自行实现解析与序列化，数据格式与原 stdx 实现保持一致。

const JK_NULL: Int64 = 0
const JK_BOOL: Int64 = 1
const JK_INT: Int64 = 2
const JK_FLOAT: Int64 = 3
const JK_STRING: Int64 = 4
const JK_ARRAY: Int64 = 5
const JK_OBJECT: Int64 = 6

public class JsonNode {
    public var kind: Int64 = JK_NULL
    public var boolVal: Bool = false
    public var intVal: Int64 = 0
    public var floatVal: Float64 = 0.0
    public var strVal: String = ""
    public var items: ArrayList<JsonNode> = ArrayList<JsonNode>()
    public var keys: ArrayList<String> = ArrayList<String>()
    public var members: ArrayList<JsonNode> = ArrayList<JsonNode>()

    public init() {}

    public static func newObject(): JsonNode {
        let n = JsonNode()
        n.kind = JK_OBJECT
        return n
    }

    public static func newArray(): JsonNode {
        let n = JsonNode()
        n.kind = JK_ARRAY
        return n
    }

    public static func newString(s: String): JsonNode {
        let n = JsonNode()
        n.kind = JK_STRING
        n.strVal = s
        return n
    }

    public static func newInt(v: Int64): JsonNode {
        let n = JsonNode()
        n.kind = JK_INT
        n.intVal = v
        return n
    }

    public static func newFloat(v: Float64): JsonNode {
        let n = JsonNode()
        n.kind = JK_FLOAT
        n.floatVal = v
        return n
    }

    public static func newBool(v: Bool): JsonNode {
        let n = JsonNode()
        n.kind = JK_BOOL
        n.boolVal = v
        return n
    }

    public func put(key: String, v: JsonNode): Unit {
        for (i in 0..keys.size) {
            if (keys[i] == key) {
                members[i] = v
                return
            }
        }
        keys.add(key)
        members.add(v)
    }

    public func add(v: JsonNode): Unit {
        items.add(v)
    }

    public func get(key: String): Option<JsonNode> {
        for (i in 0..keys.size) {
            if (keys[i] == key) {
                return Some(members[i])
            }
        }
        return None
    }

    public func at(i: Int64): JsonNode {
        return items[i]
    }

    public func size(): Int64 {
        return items.size
    }

    public func asObject(): JsonNode {
        if (this.kind != JK_OBJECT) {
            throw Exception("json: expect object")
        }
        return this
    }

    public func asArray(): JsonNode {
        if (this.kind != JK_ARRAY) {
            throw Exception("json: expect array")
        }
        return this
    }

    public func asString(): String {
        if (this.kind != JK_STRING) {
            throw Exception("json: expect string")
        }
        return this.strVal
    }

    public func asBool(): Bool {
        if (this.kind != JK_BOOL) {
            throw Exception("json: expect bool")
        }
        return this.boolVal
    }

    public func asInt(): Int64 {
        if (this.kind == JK_INT) {
            return this.intVal
        }
        if (this.kind == JK_FLOAT) {
            return Int64(this.floatVal)
        }
        throw Exception("json: expect int")
    }

    public func asFloat(): Float64 {
        if (this.kind == JK_INT) {
            return Float64(this.intVal)
        }
        if (this.kind == JK_FLOAT) {
            return this.floatVal
        }
        throw Exception("json: expect number")
    }

    public func toText(): String {
        let out = ArrayList<UInt8>()
        this.writeTo(out)
        return String.fromUtf8(out.toArray())
    }

    private func writeTo(out: ArrayList<UInt8>): Unit {
        if (this.kind == JK_NULL) {
            jsonAppendAscii(out, "null")
        } else if (this.kind == JK_BOOL) {
            jsonAppendAscii(out, if (this.boolVal) { "true" } else { "false" })
        } else if (this.kind == JK_INT) {
            jsonAppendAscii(out, this.intVal.toString())
        } else if (this.kind == JK_FLOAT) {
            jsonAppendAscii(out, jsonFloatText(this.floatVal))
        } else if (this.kind == JK_STRING) {
            jsonWriteString(out, this.strVal)
        } else if (this.kind == JK_ARRAY) {
            jsonAppendAscii(out, "[")
            for (i in 0..this.items.size) {
                if (i > 0) {
                    jsonAppendAscii(out, ",")
                }
                this.items[i].writeTo(out)
            }
            jsonAppendAscii(out, "]")
        } else {
            jsonAppendAscii(out, "{")
            for (i in 0..this.keys.size) {
                if (i > 0) {
                    jsonAppendAscii(out, ",")
                }
                jsonWriteString(out, this.keys[i])
                jsonAppendAscii(out, ":")
                this.members[i].writeTo(out)
            }
            jsonAppendAscii(out, "}")
        }
    }
}

private func jsonAppendAscii(out: ArrayList<UInt8>, s: String): Unit {
    for (b in s.toArray()) {
        out.add(b)
    }
}

// 浮点文本：使用紧凑表示，整数值不会带小数尾巴
private func jsonFloatText(v: Float64): String {
    if (v != v) {
        return "0"
    }
    if (v > 1.0e308 || v < -1.0e308) {
        return "0"
    }
    return v.format("G")
}

private func jsonWriteString(out: ArrayList<UInt8>, s: String): Unit {
    out.add(UInt8(34))
    for (b in s.toArray()) {
        if (b == UInt8(34)) {
            jsonAppendAscii(out, "\\\"")
        } else if (b == UInt8(92)) {
            jsonAppendAscii(out, "\\\\")
        } else if (b == UInt8(10)) {
            jsonAppendAscii(out, "\\n")
        } else if (b == UInt8(13)) {
            jsonAppendAscii(out, "\\r")
        } else if (b == UInt8(9)) {
            jsonAppendAscii(out, "\\t")
        } else if (b == UInt8(8)) {
            jsonAppendAscii(out, "\\b")
        } else if (b == UInt8(12)) {
            jsonAppendAscii(out, "\\f")
        } else if (b < UInt8(32)) {
            jsonAppendAscii(out, "\\u")
            jsonAppendAscii(out, jsonHex4(Int64(b)))
        } else {
            out.add(b)
        }
    }
    out.add(UInt8(34))
}

private func jsonHexAscii(d: Int64): Int64 {
    if (d > 9) {
        return 87 + d
    }
    return 48 + d
}

private func jsonHex4(v: Int64): String {
    let out = ArrayList<UInt8>()
    out.add(UInt8(jsonHexAscii((v >> 12) & 0xF)))
    out.add(UInt8(jsonHexAscii((v >> 8) & 0xF)))
    out.add(UInt8(jsonHexAscii((v >> 4) & 0xF)))
    out.add(UInt8(jsonHexAscii(v & 0xF)))
    return String.fromUtf8(out.toArray())
}

private func jsonWriteUtf8(out: ArrayList<UInt8>, cp: Int64): Unit {
    if (cp < 0x80) {
        out.add(UInt8(cp))
    } else if (cp < 0x800) {
        out.add(UInt8(0xC0 | (cp >> 6)))
        out.add(UInt8(0x80 | (cp & 0x3F)))
    } else if (cp < 0x10000) {
        out.add(UInt8(0xE0 | (cp >> 12)))
        out.add(UInt8(0x80 | ((cp >> 6) & 0x3F)))
        out.add(UInt8(0x80 | (cp & 0x3F)))
    } else {
        out.add(UInt8(0xF0 | (cp >> 18)))
        out.add(UInt8(0x80 | ((cp >> 12) & 0x3F)))
        out.add(UInt8(0x80 | ((cp >> 6) & 0x3F)))
        out.add(UInt8(0x80 | (cp & 0x3F)))
    }
}

private func jsonHexVal(b: UInt8): Int64 {
    if (b >= UInt8(48) && b <= UInt8(57)) {
        return Int64(b) - 48
    }
    if (b >= UInt8(97) && b <= UInt8(102)) {
        return Int64(b) - 87
    }
    if (b >= UInt8(65) && b <= UInt8(70)) {
        return Int64(b) - 55
    }
    throw Exception("json: bad hex")
}

private class JsonParser {
    private let buf: Array<UInt8>
    private var pos: Int64 = 0

    init(buf: Array<UInt8>) {
        this.buf = buf
    }

    private func eof(): Bool {
        return this.pos >= this.buf.size
    }

    private func peek(): UInt8 {
        if (this.eof()) {
            throw Exception("json: unexpected end")
        }
        return this.buf[this.pos]
    }

    private func next(): UInt8 {
        let b = this.peek()
        this.pos += 1
        return b
    }

    private func skipBlank(): Unit {
        while (!this.eof()) {
            let b = this.buf[this.pos]
            if (b == UInt8(32) || b == UInt8(9) || b == UInt8(10) || b == UInt8(13)) {
                this.pos += 1
            } else {
                break
            }
        }
    }

    private func expect(b: UInt8): Unit {
        if (this.next() != b) {
            throw Exception("json: unexpected char")
        }
    }

    func parseRoot(): JsonNode {
        this.skipBlank()
        let v = this.parseValue()
        this.skipBlank()
        if (!this.eof()) {
            throw Exception("json: trailing content")
        }
        return v
    }

    private func parseValue(): JsonNode {
        this.skipBlank()
        let b = this.peek()
        if (b == UInt8(123)) {
            return this.parseObject()
        }
        if (b == UInt8(91)) {
            return this.parseArray()
        }
        if (b == UInt8(34)) {
            return JsonNode.newString(this.parseString())
        }
        if (b == UInt8(116)) {
            this.expectWord("true")
            return JsonNode.newBool(true)
        }
        if (b == UInt8(102)) {
            this.expectWord("false")
            return JsonNode.newBool(false)
        }
        if (b == UInt8(110)) {
            this.expectWord("null")
            return JsonNode()
        }
        return this.parseNumber()
    }

    private func expectWord(w: String): Unit {
        for (b in w.toArray()) {
            if (this.next() != b) {
                throw Exception("json: bad literal")
            }
        }
    }

    private func parseObject(): JsonNode {
        this.expect(UInt8(123))
        let node = JsonNode.newObject()
        this.skipBlank()
        if (this.peek() == UInt8(125)) {
            this.pos += 1
            return node
        }
        while (true) {
            this.skipBlank()
            let key = this.parseString()
            this.skipBlank()
            this.expect(UInt8(58))
            let v = this.parseValue()
            node.put(key, v)
            this.skipBlank()
            let c = this.next()
            if (c == UInt8(125)) {
                return node
            }
            if (c != UInt8(44)) {
                throw Exception("json: bad object")
            }
        }
        throw Exception("json: bad object")
    }

    private func parseArray(): JsonNode {
        this.expect(UInt8(91))
        let node = JsonNode.newArray()
        this.skipBlank()
        if (this.peek() == UInt8(93)) {
            this.pos += 1
            return node
        }
        while (true) {
            node.add(this.parseValue())
            this.skipBlank()
            let c = this.next()
            if (c == UInt8(93)) {
                return node
            }
            if (c != UInt8(44)) {
                throw Exception("json: bad array")
            }
        }
        throw Exception("json: bad array")
    }

    private func parseString(): String {
        this.expect(UInt8(34))
        let out = ArrayList<UInt8>()
        while (true) {
            let b = this.next()
            if (b == UInt8(34)) {
                return String.fromUtf8(out.toArray())
            }
            if (b != UInt8(92)) {
                out.add(b)
                continue
            }
            let e = this.next()
            if (e == UInt8(34)) {
                out.add(UInt8(34))
            } else if (e == UInt8(92)) {
                out.add(UInt8(92))
            } else if (e == UInt8(47)) {
                out.add(UInt8(47))
            } else if (e == UInt8(98)) {
                out.add(UInt8(8))
            } else if (e == UInt8(102)) {
                out.add(UInt8(12))
            } else if (e == UInt8(110)) {
                out.add(UInt8(10))
            } else if (e == UInt8(114)) {
                out.add(UInt8(13))
            } else if (e == UInt8(116)) {
                out.add(UInt8(9))
            } else if (e == UInt8(117)) {
                this.parseUnicode(out)
            } else {
                throw Exception("json: bad escape")
            }
        }
        throw Exception("json: bad string")
    }

    private func parseUnicode(out: ArrayList<UInt8>): Unit {
        let hi = this.readHex4()
        var cp = hi
        if (hi >= 0xD800 && hi <= 0xDBFF) {
            if (this.next() != UInt8(92) || this.next() != UInt8(117)) {
                throw Exception("json: bad surrogate")
            }
            let lo = this.readHex4()
            if (lo < 0xDC00 || lo > 0xDFFF) {
                throw Exception("json: bad surrogate")
            }
            cp = 0x10000 + ((hi - 0xD800) << 10) + (lo - 0xDC00)
        }
        jsonWriteUtf8(out, cp)
    }

    private func readHex4(): Int64 {
        var v: Int64 = 0
        for (_ in 0..4) {
            v = (v << 4) | jsonHexVal(this.next())
        }
        return v
    }

    private func parseNumber(): JsonNode {
        let out = ArrayList<UInt8>()
        var isFloat = false
        while (!this.eof()) {
            let b = this.buf[this.pos]
            let isDigit = b >= UInt8(48) && b <= UInt8(57)
            if (!isDigit && b != UInt8(45) && b != UInt8(43) && b != UInt8(46) && b != UInt8(101) && b != UInt8(69)) {
                break
            }
            if (b == UInt8(46) || b == UInt8(101) || b == UInt8(69)) {
                isFloat = true
            }
            out.add(b)
            this.pos += 1
        }
        if (out.size == 0) {
            throw Exception("json: bad number")
        }
        let text = String.fromUtf8(out.toArray())
        if (isFloat) {
            match (Float64.tryParse(text)) {
                case Some(v) => return JsonNode.newFloat(v)
                case None => throw Exception("json: bad float")
            }
        }
        match (Int64.tryParse(text)) {
            case Some(v) => return JsonNode.newInt(v)
            case None => match (Float64.tryParse(text)) {
                case Some(v) => return JsonNode.newFloat(v)
                case None => throw Exception("json: bad number")
            }
        }
    }
}

public func parseJson(bytes: Array<UInt8>): JsonNode {
    let p = JsonParser(bytes)
    return p.parseRoot()
}

public func jsonOptString(o: JsonNode, key: String, def: String): String {
    match (o.get(key)) {
        case Some(v) =>
            try {
                return v.asString()
            } catch (_: Exception) {
                return def
            }
        case None => return def
    }
}

public func jsonOptInt(o: JsonNode, key: String, def: Int64): Int64 {
    match (o.get(key)) {
        case Some(v) =>
            try {
                return v.asInt()
            } catch (_: Exception) {
                return def
            }
        case None => return def
    }
}

public func jsonOptFloat(o: JsonNode, key: String, def: Float64): Float64 {
    match (o.get(key)) {
        case Some(v) =>
            try {
                return v.asFloat()
            } catch (_: Exception) {
                return def
            }
        case None => return def
    }
}

public func jsonOptBool(o: JsonNode, key: String, def: Bool): Bool {
    match (o.get(key)) {
        case Some(v) =>
            try {
                return v.asBool()
            } catch (_: Exception) {
                return def
            }
        case None => return def
    }
}
