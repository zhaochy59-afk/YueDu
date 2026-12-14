package ohos_app_cangjie_entry

// Transport-only data models. No prompts, retrieval or model logic here.
class AiChatReply {
    let answer: String
    let conversationId: String
    let sources: String

    init(answer: String, conversationId: String, sources: String) {
        this.answer = answer
        this.conversationId = conversationId
        this.sources = sources
    }
}

class AiChatMessage {
    let id: Int64
    let fromUser: Bool
    let content: String
    let sources: String
    let markdownSpans: Array<AiMarkdownSpan>

    init(id: Int64, fromUser: Bool, content: String, sources: String) {
        this.id = id
        this.fromUser = fromUser
        this.content = content
        this.sources = sources
        this.markdownSpans = if (fromUser) {
            [AiMarkdownSpan(content, false, 15)]
        } else {
            AiMarkdown.parse(content)
        }
    }
}
