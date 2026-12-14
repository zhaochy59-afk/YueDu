package ohos_app_cangjie_entry

import std.collection.*

class AiMarkdownSpan {
    let content: String
    let bold: Bool
    let fontSize: Int64

    init(content: String, bold: Bool, fontSize: Int64) {
        this.content = content
        this.bold = bold
        this.fontSize = fontSize
    }
}

class AiMarkdown {
    private static func inlineSpans(
        text: String,
        heading: Bool,
        size: Int64,
        result: ArrayList<AiMarkdownSpan>
    ): Unit {
        var cursor: Int64 = 0

        while (cursor < text.size) {
            match (text.indexOf("**", cursor)) {
                case None =>
                    result.add(AiMarkdownSpan(
                        text[cursor..text.size],
                        heading, size
                    ))
                    return

                case Some(start) =>
                    if (start > cursor) {
                        result.add(AiMarkdownSpan(
                            text[cursor..start],
                            heading, size
                        ))
                    }

                    let inner = start + 2

                    if (inner >= text.size) {
                        result.add(AiMarkdownSpan(
                            text[start..text.size],
                            heading, size
                        ))
                        return
                    }

                    match (text.indexOf("**", inner)) {
                        case None =>
                            result.add(AiMarkdownSpan(
                                text[start..text.size],
                                heading, size
                            ))
                            return

                        case Some(end) =>
                            if (end == inner) {
                                result.add(AiMarkdownSpan(
                                    text[start..(end + 2)],
                                    heading, size
                                ))
                            } else {
                                result.add(AiMarkdownSpan(
                                    text[inner..end],
                                    true, size
                                ))
                            }

                            cursor = end + 2
                    }
            }
        }
    }

    public static func parse(
        raw: String
    ): Array<AiMarkdownSpan> {

        let result = ArrayList<AiMarkdownSpan>()
        let lines = raw.split("\n")

        var fenced: Bool = false

        for (i in 0..lines.size) {
            let original = lines[i].trimEnd("\r")
            let trimmed = original.trimStart(" \t")

            var line = original
            var heading = false
            var size: Int64 = 15

            if (trimmed.startsWith("```") ||
                trimmed.startsWith("~~~")) {

                fenced = !fenced
                result.add(AiMarkdownSpan(
                    original, false, 15
                ))

            } else if (fenced) {

                result.add(AiMarkdownSpan(
                    original, false, 15
                ))

            } else {

                if (trimmed.startsWith("### ")) {
                    line = trimmed[4..trimmed.size]
                    heading = true
                    size = 16

                } else if (trimmed.startsWith("## ")) {
                    line = trimmed[3..trimmed.size]
                    heading = true
                    size = 18

                } else if (trimmed.startsWith("# ")) {
                    line = trimmed[2..trimmed.size]
                    heading = true
                    size = 19

                } else if (
                    trimmed.startsWith("* ") ||
                    trimmed.startsWith("- ") ||
                    trimmed.startsWith("+ ")
                ) {
                    line = "\u{2022} " +
                        trimmed[2..trimmed.size]

                } else if (trimmed.startsWith("> ")) {
                    line = "\u{2502} " +
                        trimmed[2..trimmed.size]
                }

                AiMarkdown.inlineSpans(
                    line, heading, size, result
                )
            }

            if (i + 1 < lines.size) {
                result.add(AiMarkdownSpan(
                    "\n", false, 15
                ))
            }
        }

        if (result.size == 0) {
            result.add(AiMarkdownSpan(raw, false, 15))
        }

        return result.toArray()
    }
}