package ohos_app_cangjie_entry

import std.fs.*

class ReaderSettingsStorage {

    static var filePath: String = ""

    public static func load(): (Int64, Int64) {
        try {
            if (filePath.size == 0) {
                return (18, 19)
            }

            let path = Path(filePath)

            if (!exists(path)) {
                return (18, 19)
            }

            let root = parseJson(
                File.readFrom(path)
            ).asObject()

            var fontSize = jsonOptInt(root, "fontSize", 18)
            var lineTenths = jsonOptInt(root, "lineTenths", 19)

            if (fontSize < 14) { fontSize = 14 }
            if (fontSize > 30) { fontSize = 30 }

            if (lineTenths < 14) { lineTenths = 14 }
            if (lineTenths > 26) { lineTenths = 26 }

            return (fontSize, lineTenths)

        } catch (e: Exception) {
            return (18, 19)
        }
    }

    public static func save(
        fontSize: Int64,
        lineTenths: Int64
    ): Bool {
        try {
            if (filePath.size == 0) {
                return false
            }

            let root = JsonNode.newObject()

            root.put(
                "fontSize",
                JsonNode.newInt(fontSize)
            )

            root.put(
                "lineTenths",
                JsonNode.newInt(lineTenths)
            )

            File.writeTo(
                Path(filePath),
                root.toText().toArray()
            )

            return true

        } catch (e: Exception) {
            return false
        }
    }
}