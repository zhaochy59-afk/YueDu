package ohos_app_cangjie_entry

import kit.ArkUI.*
import ohos.ark_interop.*
import ohos.file.fs.{FileIo, OpenMode}
import ohos.file.fileuri.FileUri
import ohos.app.ability.ui_ability.*
import ohos.arkui.state_macro_manage.*
import std.collection.*

class MobileProgressWrite {
    let novelId: Int64
    let chapterNo: Int64
    let ratio: Float64
    let token: String
    let request: Int64

    init(novelId: Int64, chapterNo: Int64, ratio: Float64,
         token: String, request: Int64) {
        this.novelId = novelId
        this.chapterNo = chapterNo
        this.ratio = ratio
        this.token = token
        this.request = request
    }
}

@Entry
@Component
class EntryView {
    @State var novels: Array<Novel> = []
    @State var selectedCategory: String = "全部"
    @State var searchText: String = ""
    @State var loading: Bool = true
    @State var loadFailed: Bool = false
    @State var detailNovel: Option<Novel> = Option<Novel>.None
    @State var recentNovels: Array<Novel> = []
    @State var shelfNovels: Array<Novel> = []
    @State var activeTab: Int64 = 0
    @State var isLoggedIn: Bool = false
    @State var isAdmin: Bool = false
    @State var deleteConfirmId: Int64 = 0
    @State var deleteBusy: Bool = false
    @State var deleteError: String = ""
    @State var username: String = ""
    @State var loginUsername: String = ""
    @State var loginPassword: String = ""
    @State var registerUsername: String = ""
    @State var registerPassword: String = ""
    @State var showLogin: Bool = true
    @State var authError: String = ""
    @State var passwordChangeOpen: Bool = false
    @State var passwordChangeBusy: Bool = false
    @State var changeOldPassword: String = ""
    @State var changeNewPassword: String = ""
    @State var changeConfirmPassword: String = ""
    @State var passwordChangeError: String = ""
    @State var passwordChangeNotice: String = ""
    @State var comments: Array<Comment> = []
    @State var commentText: String = ""
    @State var commentError: String = ""

    @State var readerPage: Int64 = 0
    @State var readerBookId: Int64 = 0
    @State var readerBookTitle: String = ""
    @State var readerChapters: Array<ReaderChapter> = []
    @State var readerIndex: Int64 = 0
    @State var readerLoading: Bool = false
    @State var readerError: String = ""
    @State var readerContent: String = ""

    // AI assistant state. Page 3 is independent of the original reader pages.
    @State var aiMessages: Array<AiChatMessage> = []
    @State var aiInput: String = ""
    @State var aiBusy: Bool = false
    @State var knowledgeStatus: String = "unknown"
    @State var knowledgeCompleted: Int64 = 0
    @State var knowledgeTotal: Int64 = 0
    @State var knowledgeBusy: Bool = false
    @State var knowledgeError: String = ""
    var knowledgeRequest: Int64 = 0

    // Temporary management entry for logged-in users. Server-side role checks later.
    @State var importVisible: Bool = false
    @State var importBusy: Bool = false
    @State var importTitle: String = ""
    @State var importAuthor: String = ""
    @State var importUri: String = ""
    @State var importFileName: String = ""
    @State var importMessage: String = ""
    @State var importError: String = ""

    @State var aiSourceChapter: String = ""
    @State var aiSourceTitle: String = ""
    @State var aiSourceContent: String = ""
    @State var aiSourceError: String = ""
    @State var aiSourceLoading: Bool = false
    @State var aiSourceLocalChapter: Int64 = 0

    var aiSourceRequest: Int64 = 0
    @State var aiStreamText: String = ""
    @State var aiStreamSources: String = ""
    @State var aiError: String = ""
    @State var aiConversationId: String = ""
    var aiBookId: Int64 = 0
    var aiOwnerToken: String = ""
    var aiRequest: Int64 = 0
    let aiScroller = Scroller()
    var aiViewportHeight: Float64 = 0.0
    var aiContentHeight: Float64 = 0.0
    var aiScrollPending: Bool = false

    // Mobile Reader Settings V1
    @State var readerFontSize: Int64 = 18
    @State var readerLineTenths: Int64 = 19
    @State var readerSettingsError: String = ""
    @State var readerSettingsVisible: Bool = false

    func loadReaderSettings(): Unit {
        let (fontSize, lineTenths) =
            ReaderSettingsStorage.load()

        this.readerFontSize = fontSize
        this.readerLineTenths = lineTenths
    }

    func saveReaderSettings(): Unit {
        let ok = ReaderSettingsStorage.save(
            this.readerFontSize,
            this.readerLineTenths
        )

        this.readerSettingsError = if (ok) {
            ""
        } else {
            "阅读设置保存失败"
        }
    }

    func adjustReaderFont(step: Int64): Unit {
        var value = this.readerFontSize + step

        if (value < 14) { value = 14 }
        if (value > 30) { value = 30 }

        this.readerFontSize = value
        this.saveReaderSettings()
    }

    func adjustReaderLine(step: Int64): Unit {
        var value = this.readerLineTenths + step

        if (value < 14) { value = 14 }
        if (value > 26) { value = 26 }

        this.readerLineTenths = value
        this.saveReaderSettings()
    }

    func resetReaderSettings(): Unit {
        this.readerFontSize = 18
        this.readerLineTenths = 19
        this.saveReaderSettings()
    }
    var readerRequest: Int64 = 0

    // Mobile Reading Progress V1
    @State var readerProgressStatus: String = ""
    @State var readerSaveBusy: Bool = false

    let readerScroller = Scroller()

    var readerViewportHeight: Float64 = 0.0
    var readerContentHeight: Float64 = 0.0
    var readerResumeRatio: Float64 = 0.0
    var readerLastRatio: Float64 = -1.0
    var readerScrollReady: Bool = false

    var readerWriteQueue: ArrayList<MobileProgressWrite> =
        ArrayList<MobileProgressWrite>()

    func clampReaderRatio(value: Float64): Float64 {
        if (value < 0.0) { return 0.0 }
        if (value > 1.0) { return 1.0 }
        return value
    }

    func queueReaderProgress(value: Float64) {
        if (!true || false) {
            return
        }

        if (this.readerPage != 2 || this.readerLoading) {
            return
        }

        if (this.readerError.size > 0 ||
            this.readerIndex < 0 ||
            this.readerIndex >= this.readerChapters.size) {
            return
        }

        let ratio = this.clampReaderRatio(value)

        if (ratio == this.readerLastRatio) { return }

        this.readerLastRatio = ratio

        let item = MobileProgressWrite(
            this.readerBookId,
            this.readerChapters[this.readerIndex].chapterNo,
            ratio,
            AuthStore.token,
            this.readerRequest
        )

        this.readerWriteQueue.add(item)
        this.readerProgressStatus = "正在保存进度..."
        this.runNextReaderWrite()
    }

    func runNextReaderWrite(): Unit {
        if (this.readerSaveBusy ||
            this.readerWriteQueue.size == 0) {
            return
        }

        this.readerSaveBusy = true

        let item = this.readerWriteQueue[0]
        this.readerWriteQueue.remove(0..1)

        spawn {
            => try {
                let code = if (AuthStore.token == item.token) {
                    NovelApi.saveReadingProgress(
                        item.novelId,
                        item.chapterNo,
                        item.ratio
                    )
                } else {
                    401
                }

                launch {
                    this.finishReaderWrite(item, code)
                }
            } catch (e: Exception) {
                launch {
                    this.finishReaderWrite(item, -1)
                }
            }
        }
    }

    func finishReaderWrite(item: MobileProgressWrite, code: Int64): Unit {
        this.readerSaveBusy = false

        if (this.readerRequest == item.request) {
            if (code == 202) {
                this.readerProgressStatus =
                    "阅读进度已保存至本地"
            } else if (code == 200) {
                this.readerProgressStatus =
                    "进度已保存 ${Int64(item.ratio * 100.0)}%"
            } else {
                if (this.readerLastRatio == item.ratio) {
                    this.readerLastRatio = -1.0
                }

                this.readerProgressStatus = if (code == 401) {
                    "登录已过期，请重新登录"
                } else {
                    "阅读进度保存失败"
                }
            }
        }

        this.runNextReaderWrite()
    }

    func restoreReaderPosition() {
        if (this.readerScrollReady ||
            this.readerLoading ||
            this.readerPage != 2 ||
            this.readerError.size > 0 ||
            this.readerViewportHeight <= 0.0 ||
            this.readerContentHeight <= 0.0) {
            return
        }

        let distance =
            this.readerContentHeight - this.readerViewportHeight

        let target = if (distance > 0.0) {
            distance * this.readerResumeRatio
        } else {
            0.0
        }

        try {
            this.readerScroller.scrollTo(
                xOffset: 0.vp,
                yOffset: target.vp
            )

            this.readerScrollReady = true
        } catch (e: Exception) {
            this.readerProgressStatus = "恢复滚动位置失败"
        }
    }

    func saveReaderPosition() {
        if (!this.readerScrollReady ||
            this.readerLoading ||
            this.readerPage != 2) {
            return
        }

        let distance =
            this.readerContentHeight - this.readerViewportHeight

        try {
            let offset = this.readerScroller.currentOffset().getOrThrow()

            let ratio = if (distance > 0.0) {
                offset.yOffset / distance
            } else {
                0.0
            }

            this.queueReaderProgress(ratio)
        } catch (e: Exception) {}
    }

    func resumeReading(novel: Novel) {
        if (this.readerSaveBusy) { return }

        this.beginReaderContents(novel, true)
    }


    let categories: Array<String> = ["全部", "古典小说"]

    func openContents(novel: Novel) {
        this.beginReaderContents(novel, false)
    }

    func beginReaderContents(novel: Novel, continueSaved: Bool) {
        this.readerBookId = novel.id
        this.readerBookTitle = novel.title
        this.readerChapters = []
        this.readerIndex = 0
        this.readerPage = 1
        this.loadReaderContents(continueSaved)
    }

    func loadContents() {
        this.loadReaderContents(false)
    }

    func loadReaderContents(continueSaved: Bool) {
        this.readerRequest += 1
        let request = this.readerRequest
        let bookId = this.readerBookId
        this.readerLoading = true
        this.readerError = ""
        spawn {
            => try {
                let list = NovelApi.listChapters(bookId)

                let (savedChapter, savedRatio) = if (continueSaved) {
                    NovelApi.getReadingProgress(bookId)
                } else {
                    (Int64(0), 0.0)
                }
                launch {
                    if (this.readerRequest == request) {
                        this.readerChapters = list
                        this.readerLoading = false
                        if (list.size == 0) {
                            this.readerError = "暂无章节"
                        } else if (savedChapter > 0) {
                            for (i in 0..list.size) {
                                if (list[i].chapterNo == savedChapter) {
                                    this.openChapterAt(i, savedRatio)
                                    break
                                }
                            }
                        }
                    }
                }
            } catch (e: Exception) {
                launch {
                    if (this.readerRequest == request) {
                        this.readerError = if (continueSaved) {
                            "读取进度失败，请检查登录状态或网络"
                        } else {
                            "目录加载失败，请检查后端服务"
                        }
                        this.readerLoading = false
                    }
                }
            }
        }
    }

    func openChapter(position: Int64) {
        this.openChapterAt(position, 0.0)
    }

    func openChapterAt(position: Int64, resumeRatio: Float64) {
        if (position < 0 || position >= this.readerChapters.size) { return }
        this.saveReaderPosition()

        this.readerScrollReady = false
        this.readerViewportHeight = 0.0
        this.readerContentHeight = 0.0
        this.readerResumeRatio = this.clampReaderRatio(resumeRatio)
        this.readerLastRatio = -1.0

        this.readerProgressStatus = if (this.isLoggedIn) {
            "正在加载阅读位置..."
        } else {
            "登录后可自动保存进度"
        }

        this.readerIndex = position
        this.readerPage = 2
        this.readerLoading = true
        this.readerError = ""
        this.readerContent = ""
        this.readerRequest += 1
        let request = this.readerRequest
        let bookId = this.readerBookId
        let chapterNo = this.readerChapters[position].chapterNo

        let nextChapterNo = if (
            position + 1 < this.readerChapters.size
        ) {
            this.readerChapters[position + 1].chapterNo
        } else {
            Int64(0)
        }
        spawn {
            => try {
                let content = NovelApi.readChapter(bookId, chapterNo)
                launch {
                    if (this.readerRequest == request) {
                        this.readerContent = content
                        this.readerLoading = false
                        if (content.size == 0) {
                            this.readerError = "本章暂无正文"
                        } else {
                            this.queueReaderProgress(this.readerResumeRatio)

                            NovelApi.prefetchChapter(
                                bookId,
                                nextChapterNo
                            )
                        }
                    }
                }
            } catch (e: Exception) {
                launch {
                    if (this.readerRequest == request) {
                        this.readerError = "正文加载失败，请检查后端服务"
                        this.readerLoading = false
                    }
                }
            }
        }
    }

    // The assistant uses the current book, but never alters its reading data.
    func aiBookSupported(): Bool {
        return this.knowledgeStatus == "ready"
    }

    func refreshKnowledge(start: Bool): Unit {
        if (start && !this.isAdmin) { return }
        if (this.knowledgeBusy || !this.isLoggedIn || AuthStore.token.size == 0) { return }
        let id = this.readerBookId
        let token = AuthStore.token
        this.knowledgeRequest += 1
        let request = this.knowledgeRequest
        this.knowledgeBusy = true
        this.knowledgeError = ""
        spawn {
            => try {
                let info = NovelApi.getKnowledgeStatus(id, start)
                launch {
                    if (this.knowledgeRequest == request && this.readerBookId == id && AuthStore.token == token) {
                        this.knowledgeStatus = info.status
                        this.knowledgeCompleted = info.completed
                        this.knowledgeTotal = info.total
                        this.knowledgeBusy = false
                    }
                }
            } catch (e: Exception) {
                let message = e.message
                launch {
                    if (this.knowledgeRequest == request && this.readerBookId == id && AuthStore.token == token) {
                        this.knowledgeError = message
                        this.knowledgeBusy = false
                    }
                }
            }
        }
    }

    func knowledgeLabel(): String {
        if (this.knowledgeBusy) { return "正在查询或启动知识库…" }
        if (this.knowledgeStatus == "running") { return "知识库构建中" }
        if (this.knowledgeStatus == "importing") { return "正在导入" }
        if (this.knowledgeStatus == "pending") { return "等待知识库构建" }
        if (this.knowledgeStatus == "not_imported") { return "尚未构建知识库" }
        if (this.knowledgeStatus == "paused") { return "知识库分析已暂停" }
        if (this.knowledgeStatus == "failed" || this.knowledgeStatus == "incomplete") { return "知识库分析未完成" }
        return "等待查询知识库状态"
    }

    func canStartKnowledge(): Bool {
        return this.isLoggedIn && this.isAdmin && !this.knowledgeBusy && (this.knowledgeStatus == "not_imported" ||
            this.knowledgeStatus == "pending" || this.knowledgeStatus == "failed" ||
            this.knowledgeStatus == "incomplete")
    }



    func testDocumentPicker(): Unit {
        if (!this.isAdmin || this.importBusy) { return }

        this.importError = ""

        try {
            let runtime = MainAbility.getPickerRuntime()
            let context = runtime.mainContext

            let logger = context.object()

            let logFunc = context.function {
                ctx, info =>
                println("[DocumentPicker] ArkTS log")
                ctx.undefined().toJSValue()
            }

            logger["log"] = logFunc.toJSValue()
            logger["info"] = logFunc.toJSValue()
            logger["warn"] = logFunc.toJSValue()
            logger["error"] = logFunc.toJSValue()
            logger["debug"] = logFunc.toJSValue()

            context.global["console"] = logger.toJSValue()




            let module = context.requireSystemNativeModule("file.picker")
            let obj = module.asObject()

            let host = MainAbility.pickerHost.getOrThrow()
            let abilityContext = host.context.toJSValue(context)

            let picker = obj["DocumentViewPicker"]
                .asClass().new(abilityContext).asObject()

            let options = context.object()
            options["maxSelectNumber"] = context.number(1.0).toJSValue()

            let result = picker.callMethod(
                "select",
                options.toJSValue()
            ).asPromise()

            let success = context.function {
                ctx, info =>
                try {
                    let selected = info[0].asObject()
                    let count = selected["length"].toNumber()

                    if (count > 0.0) {
                        let uri = selected["0"].asString().toString()
                        let fileName = FileUri(uri).name

                        if (!fileName.endsWith(".txt") &&
                            !fileName.endsWith(".TXT")) {
                            this.importError = "请选择 TXT 格式的小说文件"
                        } else {
                            this.importUri = uri
                            this.importFileName = fileName
                            this.importError = ""

                            if (this.importTitle.size == 0) {
                                this.importTitle =
                                    fileName[0..(fileName.size - 4)]
                            }
                        }
                    } else {
                        this.importError = ""
                    }
                } catch (e: Exception) {
                    this.importError = e.message
                }

                ctx.undefined().toJSValue()
            }

            let failure = context.function {
                ctx, info =>
                try {
                    let err = info[0].asObject()
                    let code = err["code"].toNumber()
                    let message = err["message"].asString().toString()
                    this.importError = "Picker error: ${code}, ${message}"
                    println(this.importError)
                } catch (e: Exception) {
                    this.importError = "Cannot parse picker error: ${e.message}"
                }
                ctx.undefined().toJSValue()
            }

            result.then(success, onRejected: Some(failure))

        } catch (e: Exception) {
            this.importError = "文件选择失败: ${e.message}"
        }
    }


    func readNovelFile(uri: String): Array<Byte> {
        let file = FileIo.open(uri, mode: OpenMode.READ_ONLY)

        let bytes = ArrayList<Byte>()
        let buffer = Array<Byte>(65536, repeat: 0)

        try {
            var n = FileIo.read(file.fd, buffer)

            while (n > 0) {
                if (bytes.size + n > 10485760) {
                    throw Exception("小说文件不能超过10MB")
                }

                for (j in 0..n) {
                    bytes.add(buffer[j])
                }

                n = FileIo.read(file.fd, buffer)
            }
        } finally {
            FileIo.close(file)
        }

        if (bytes.size == 0) {
            throw Exception("小说文件为空")
        }

        return bytes.toArray()
    }

    func submitNovelImport(): Unit {
        if (!this.isAdmin) {
            this.importError = "仅管理员可以导入小说"
            return
        }
        if (this.importBusy) { return }
        if (!this.isLoggedIn || AuthStore.token.size == 0) {
            this.importError = "请先登录"
            return
        }
        let title = this.importTitle.trimStart(" \t\r\n").trimEnd(" \t\r\n")
        let author = this.importAuthor
        let uri = this.importUri

        if (uri.size == 0) {
            this.importError = "请先选择本地 TXT 小说文件"
            return
        }

        if (title.size == 0) {
            this.importError = "请输入书名"
            return
        }
        let token = AuthStore.token
        this.importBusy = true
        this.importError = ""
        this.importMessage = ""
        spawn {
            => try {
                let bytes = this.readNovelFile(uri)
                let (id, name) = NovelApi.importTxt(title, author, bytes)
                launch {
                    this.importBusy = false
                    if (AuthStore.token == token) {
                        this.importVisible = false
                        this.importTitle = ""
                        this.importAuthor = ""
                        this.importUri = ""
                        this.importFileName = ""
                        this.importMessage = "已导入《${name}》，可阅读，AI状态请在阅读助手查看。"
                        this.resetFilter()
                        this.loadAll()
                    }
                }
            } catch (e: Exception) {
                let message = e.message
                launch {
                    this.importBusy = false
                    if (AuthStore.token == token) { this.importError = message }
                }
            }
        }
    }

    func resetAiChat(): Unit {
        this.aiRequest += 1
        this.aiMessages = []
        this.aiInput = ""
        this.aiError = ""
        this.aiConversationId = ""
        this.aiBusy = false
        this.aiStreamText = ""
        this.aiStreamSources = ""
        this.aiScrollPending = false
    }

    func openAiChat(): Unit {
        if (this.readerPage != 2 || this.readerLoading || this.readerError.size > 0) {
            return
        }
        // Save the visible scroll position before unmounting the reader UI.
        if (this.readerScrollReady) {
            this.saveReaderPosition()
            if (this.readerLastRatio >= 0.0) {
                this.readerResumeRatio = this.readerLastRatio
            }
        }
        if (this.aiBookId != this.readerBookId || this.aiOwnerToken != AuthStore.token) {
            this.resetAiChat()
            this.aiBookId = this.readerBookId
            this.aiOwnerToken = AuthStore.token
        }
        this.readerSettingsVisible = false
        this.aiViewportHeight = 0.0
        this.aiContentHeight = 0.0
        this.aiScrollPending = true
        this.readerPage = 3
        this.knowledgeRequest += 1
        this.knowledgeStatus = "unknown"
        this.knowledgeCompleted = 0
        this.knowledgeTotal = 0
        this.knowledgeBusy = false
        this.knowledgeError = ""
        this.refreshKnowledge(false)
    }

    func openAiSource(chapterKey: String): Unit {

        if (this.readerPage != 3) { return }

        if (this.aiBusy) {
            this.aiError = "请等待当前回答生成完成"
            return
        }

        this.aiSourceRequest += 1

        let request = this.aiSourceRequest
        let bookId = this.readerBookId

        this.aiSourceChapter = chapterKey
        this.aiSourceTitle = ""
        this.aiSourceContent = ""
        this.aiSourceError = ""
        this.aiSourceLocalChapter = 0
        this.aiSourceLoading = true

        this.readerPage = 4

        spawn {
            => try {

                let (title, content, localChapter) =
                    NovelApi.getAiSource(
                        bookId, chapterKey
                    )

                launch {
                    if (this.aiSourceRequest == request &&
                        this.readerPage == 4) {

                        this.aiSourceTitle = title
                        this.aiSourceContent = content
                        this.aiSourceLocalChapter =
                            localChapter

                        this.aiSourceLoading = false
                    }
                }

            } catch (e: Exception) {

                let message = e.message

                launch {
                    if (this.aiSourceRequest == request &&
                        this.readerPage == 4) {

                        this.aiSourceError = message
                        this.aiSourceLoading = false
                    }
                }
            }
        }
    }

    func closeAiSource(): Unit {

        this.aiSourceRequest += 1
        this.aiSourceLoading = false

        this.aiViewportHeight = 0.0
        this.aiContentHeight = 0.0
        this.aiScrollPending = true

        this.readerPage = 3
    }

    func jumpToLocalSource(): Unit {

        if (this.aiSourceLocalChapter <= 0 ||
            this.aiSourceLoading) {
            return
        }

        for (i in 0..this.readerChapters.size) {

            if (this.readerChapters[i].chapterNo ==
                this.aiSourceLocalChapter) {

                this.aiSourceRequest += 1

                this.openChapterAt(i, 0.0)

                return
            }
        }

        this.aiSourceError = "本地目录中没有对应章节"
    }

    func closeAiChat(): Unit {
        // Keep the already loaded chapter; no second network request is needed.
        this.readerScrollReady = false
        this.readerViewportHeight = 0.0
        this.readerContentHeight = 0.0
        this.readerPage = 2
    }

    func scrollAiToLatest(): Unit {
        if (!this.aiScrollPending || this.readerPage != 3 ||
            this.aiContentHeight <= 0.0 || this.aiViewportHeight <= 0.0) {
            return
        }
        let distance = this.aiContentHeight - this.aiViewportHeight
        let target = if (distance > 0.0) { distance } else { 0.0 }
        try {
            this.aiScroller.scrollTo(xOffset: 0.vp, yOffset: target.vp)
            this.aiScrollPending = false
        } catch (e: Exception) {}
    }

    func appendAiMessage(fromUser: Bool, content: String, sources: String): Unit {
        let messages = ArrayList<AiChatMessage>()
        for (item in this.aiMessages) { messages.add(item) }
        messages.add(AiChatMessage(this.aiMessages.size + 1, fromUser, content, sources))
        this.aiScrollPending = true
        this.aiMessages = messages.toArray()
    }

    func sendAiQuestion(): Unit {
        if (this.aiBusy) { return }

        if (!this.aiBookSupported()) {
            this.aiError = "该小说的AI知识库尚未构建"
            return
        }

        if (!this.isLoggedIn || AuthStore.token.size == 0) {
            this.aiError = "请返回阅读器，在我的页面登录后使用AI助手"
            return
        }

        let question = this.aiInput.trimStart(" \t\r\n").trimEnd(" \t\r\n")

        if (question.size == 0) { return }

        let bookId = this.readerBookId
        let token = AuthStore.token
        let conversationId = this.aiConversationId

        this.aiRequest += 1

        let request = this.aiRequest

        this.aiError = ""
        this.aiInput = ""
        this.aiStreamText = ""
        this.aiStreamSources = ""
        this.aiBusy = true

        this.appendAiMessage(true, question, "")

        spawn {
            => try {

                let reply = NovelApi.askAiStream(
                    bookId,
                    question,
                    conversationId,
                    { content: String, cid: String, sources: String =>

                        launch {
                            if (this.aiRequest == request &&
                                this.aiBusy &&
                                AuthStore.token == token) {

                                if (cid.size > 0) {
                                    this.aiConversationId = cid
                                }

                                this.aiScrollPending = true
                                this.aiStreamText = content
                                this.aiStreamSources = sources
                            }
                        }
                    }
                )

                launch {
                    if (this.aiRequest == request) {

                        if (AuthStore.token == token) {

                            this.aiConversationId = reply.conversationId

                            this.aiStreamText = ""
                            this.aiStreamSources = ""

                            // Final answer uses the existing Markdown renderer.
                            this.appendAiMessage(
                                false,
                                reply.answer,
                                reply.sources
                            )

                        } else {
                            this.resetAiChat()
                        }

                        this.aiBusy = false
                    }
                }

            } catch (e: Exception) {

                let message = e.message

                launch {
                    if (this.aiRequest == request) {

                        if (AuthStore.token == token) {

                            this.aiError = message

                            if (this.aiStreamText.size > 0) {

                                this.appendAiMessage(
                                    false,
                                    this.aiStreamText + "\n\n（生成中断）",
                                    this.aiStreamSources
                                )

                            } else {

                                this.appendAiMessage(
                                    false,
                                    "回答失败：" + message,
                                    ""
                                )
                            }

                        } else {
                            this.resetAiChat()
                        }

                        this.aiStreamText = ""
                        this.aiStreamSources = ""
                        this.aiBusy = false
                    }
                }
            }
        }
    }

    func returnToContents() {
        this.readerSettingsVisible = false
        this.saveReaderPosition()
        this.readerScrollReady = false
        this.readerRequest += 1
        this.readerPage = 1
        this.readerLoading = false
        this.readerError = ""
        this.readerContent = ""
    }

    func closeReader() {
        this.readerSettingsVisible = false
        this.saveReaderPosition()
        this.readerScrollReady = false
        this.readerRequest += 1
        this.readerPage = 0
        this.readerLoading = false
        this.readerError = ""
        this.readerContent = ""
    }


    func loadAll() {
        this.loading = true
        this.loadFailed = false
        spawn {
            => try {
                let list = NovelApi.fetchAllNovels()
                launch {
                    this.novels = list
                    RecentStore.retain(list)
                    this.recentNovels = RecentStore.toArray()
                    this.loading = false
                    this.loadFailed = (list.size == 0)
                    this.loadUserState()
                }
            } catch (e: Exception) {
                launch {
                    this.loadFailed = true
                    this.loading = false
                }
            }
        }
    }

    func loadUserState() {
        spawn {
            => try {
                let (ok, user) = NovelApi.me()
                launch {
                    this.isLoggedIn = ok
                    this.username = if (ok) { user.username } else { "" }
                    this.isAdmin = ok && user.isAdmin
                    if (ok) { this.loadShelf() }
                }
            } catch (e: Exception) {}
        }
    }

    func loadShelf() {
        spawn {
            => try {
                let items = NovelApi.listShelf()
                let list = ArrayList<Novel>()
                for (it in items) {
                    for (n in this.novels) {
                        if (n.id == it.novelId) { list.add(n); break }
                    }
                }
                launch { this.shelfNovels = list.toArray() }
            } catch (e: Exception) {}
        }
    }

    func trimmedKeyword(): String {
        return this.searchText.trimStart(" \t\r\n").trimEnd(" \t\r\n")
    }

    func matchKeyword(novel: Novel, keyword: String): Bool {
        if (keyword.size == 0) {
            return true
        }
        let key = keyword.toAsciiLower()
        return novel.title.toAsciiLower().contains(key) || novel.author.toAsciiLower().contains(key)
    }

    func filteredNovels(): Array<Novel> {
        let cat = this.selectedCategory
        let keyword = this.trimmedKeyword()
        let result: ArrayList<Novel> = ArrayList()
        for (n in this.novels) {
            if (cat != "全部" && n.category != cat) {
                continue
            }
            if (!this.matchKeyword(n, keyword)) {
                continue
            }
            result.add(n)
        }
        return result.toArray()
    }

    func selectCategory(cat: String) {
        this.selectedCategory = cat
    }

    func clearSearch() {
        this.searchText = ""
    }

    func onSearchSubmit(value: String) {
        this.searchText = value.trimStart(" \t\r\n").trimEnd(" \t\r\n")
    }

    func emptyHintText(): String {
        let keyword = this.trimmedKeyword()
        let cat = this.selectedCategory
        if (keyword.size > 0 && cat != "全部") {
            return "「${keyword}」在「${cat}」分类下无结果"
        }
        if (keyword.size > 0) {
            return "没有书名或作者包含「${keyword}」的作品"
        }
        return "「${cat}」分类下暂无作品"
    }

    func resetFilter() {
        this.searchText = ""
        this.selectedCategory = "全部"
    }

    func openDetail(n: Novel) {
        this.deleteConfirmId = 0
        this.deleteError = ""
        RecentStore.add(n)
        this.recentNovels = RecentStore.toArray()
        this.detailNovel = Some(n)
        this.loadComments(n.id)
    }

    func loadComments(nid: Int64) {
        spawn {
            => try {
                let cs = NovelApi.listComments(nid)
                launch { this.comments = cs }
            } catch (e: Exception) { launch { this.comments = [] } }
        }
    }


    func submitNovelDelete(novel: Novel): Unit {
        if (!this.isLoggedIn ||
            !this.isAdmin ||
            this.deleteBusy ||
            this.deleteConfirmId != novel.id) {
            return
        }

        let id = novel.id
        let token = AuthStore.token

        this.deleteBusy = true
        this.deleteError = ""

        spawn {
            => try {
                let (ok, error) = NovelApi.deleteNovel(id)

                launch {
                    this.deleteBusy = false

                    if (AuthStore.token == token) {
                        if (ok) {
                            let remaining = ArrayList<Novel>()

                            for (book in this.novels) {
                                if (book.id != id) {
                                    remaining.add(book)
                                }
                            }

                            this.novels = remaining.toArray()

                            RecentStore.retain(this.novels)
                            this.recentNovels = RecentStore.toArray()

                            this.deleteConfirmId = 0
                            this.detailNovel = Option<Novel>.None
                            this.importMessage = "已删除小说《${novel.title}》"

                            this.resetFilter()
                            this.loadAll()
                        } else {
                            this.deleteError = error
                        }
                    }
                }

            } catch (e: Exception) {
                launch {
                    this.deleteBusy = false
                    this.deleteError = "删除小说失败"
                }
            }
        }
    }

    func closeDetail() {
        this.detailNovel = Option<Novel>.None
    }

    func switchToRegister() {
        this.showLogin = false
        this.authError = ""
    }

    func switchToLogin() {
        this.showLogin = true
        this.authError = ""
    }

    func isInShelf(nid: Int64): Bool {
        for (n in this.shelfNovels) {
            if (n.id == nid) { return true }
        }
        return false
    }

    func toggleShelf(n: Novel) {
        if (!this.isLoggedIn) {
            this.authError = "请先登录"
            return
        }
        spawn {
            => try {
                if (this.isInShelf(n.id)) {
                    let _ = NovelApi.removeFromShelf(n.id)
                    this.loadShelf()
                } else {
                    let _ = NovelApi.addToShelf(n.id)
                    this.loadShelf()
                }
            } catch (e: Exception) {}
        }
    }

    func submitComment(nid: Int64) {
        if (!this.isLoggedIn) {
            this.commentError = "请先登录"
            return
        }
        if (this.commentText.trimStart(" \t").trimEnd(" \t").size == 0) {
            this.commentError = "评论内容不能为空"
            return
        }
        spawn {
            => try {
                let (ok, err, c) = NovelApi.addComment(nid, this.commentText)
                launch {
                    if (ok) {
                        this.commentText = ""
                        this.commentError = ""
                        this.loadComments(nid)
                    } else {
                        this.commentError = err
                    }
                }
            } catch (e: Exception) { launch { this.commentError = "评论失败" } }
        }
    }

    func deleteOwnComment(cid: Int64, nid: Int64) {
        spawn {
            => try {
                let _ = NovelApi.deleteComment(cid)
                launch { this.loadComments(nid) }
            } catch (e: Exception) {}
        }
    }

    func doLogin() {
        this.passwordChangeNotice = ""
        this.authError = ""
        if (this.loginUsername.size == 0 || this.loginPassword.size == 0) {
            this.authError = "请输入用户名和密码"
            return
        }
        spawn {
            => try {
                let (ok, err, user) = NovelApi.login(this.loginUsername, this.loginPassword)
                launch {
                    if (ok) {
                        this.isLoggedIn = true
                        this.username = user.username
                        this.isAdmin = user.isAdmin
                        this.loginPassword = ""
                        this.authError = ""
                        this.loadShelf()
                    } else {
                        this.authError = err
                    }
                }
            } catch (e: Exception) { launch { this.authError = "登录失败" } }
        }
    }

    func doRegister() {
        this.passwordChangeNotice = ""
        this.authError = ""
        if (this.registerUsername.size == 0 || this.registerPassword.size == 0) {
            this.authError = "请输入用户名和密码"
            return
        }
        spawn {
            => try {
                let (ok, err, user) = NovelApi.register(this.registerUsername, this.registerPassword)
                launch {
                    if (ok) {
                        this.isLoggedIn = true
                        this.username = user.username
                        this.isAdmin = user.isAdmin
                        this.registerPassword = ""
                        this.authError = ""
                        this.loadShelf()
                    } else {
                        this.authError = err
                    }
                }
            } catch (e: Exception) { launch { this.authError = "注册失败" } }
        }
    }

    func closePasswordChange() {
        if (this.passwordChangeBusy) {
            return
        }
        this.passwordChangeOpen = false
        this.changeOldPassword = ""
        this.changeNewPassword = ""
        this.changeConfirmPassword = ""
        this.passwordChangeError = ""
    }

    func openPasswordChange() {
        if (this.passwordChangeBusy) {
            return
        }
        this.closePasswordChange()
        this.passwordChangeOpen = true
        this.passwordChangeNotice = ""
    }

    func doChangePassword() {
        if (!this.isLoggedIn || this.passwordChangeBusy) {
            return
        }

        this.passwordChangeError = ""

        if (this.changeOldPassword.size == 0) {
            this.passwordChangeError = "请输入当前密码"
            return
        }

        if (this.changeNewPassword.size == 0) {
            this.passwordChangeError = "请输入新密码"
            return
        }

        if (this.changeNewPassword != this.changeConfirmPassword) {
            this.passwordChangeError = "两次输入的新密码不一致"
            return
        }

        let oldPassword = this.changeOldPassword
        let newPassword = this.changeNewPassword

        this.passwordChangeBusy = true

        spawn {
            => try {
                let (ok, err) = NovelApi.changePassword(oldPassword, newPassword)

                launch {
                    this.passwordChangeBusy = false

                    if (ok) {
                        this.closePasswordChange()
                        this.doLogout()
                        this.passwordChangeNotice = "密码修改成功，请使用新密码登录"
                    } else {
                        this.passwordChangeError = err
                    }
                }
            } catch (e: Exception) {
                launch {
                    this.passwordChangeBusy = false
                    this.passwordChangeError = "修改密码失败，请检查网络连接"
                }
            }
        }
    }

    func doLogout() {
        if (this.passwordChangeBusy) {
            return
        }
        this.closePasswordChange()
        this.passwordChangeNotice = ""
        spawn {
            => try {
                try {
                    NovelApi.logout()
                } catch (e: Exception) {
                    AuthStore.clear()
                }
                launch {
                    this.isLoggedIn = false
                    this.username = ""
                    this.isAdmin = false
                    this.shelfNovels = []
                    this.resetAiChat()
                    this.aiOwnerToken = ""
                    this.knowledgeRequest += 1
                    this.knowledgeStatus = "unknown"
                    this.knowledgeBusy = false
                    this.importVisible = false
                    this.importTitle = ""
                    this.importAuthor = ""
                    this.importUri = ""
                    this.importFileName = ""
                    this.importError = ""
                    this.importMessage = ""
                }
            } catch (e: Exception) {}
        }
    }

    func build() {
        Column {
            if (this.readerPage == 4) {
                this.AiSourcePage()
            } else if (this.readerPage == 3) {
                this.AiChatPage()
            } else if (this.readerPage == 1) {
                this.ContentsPage()
            } else if (this.readerPage == 2) {
                this.ReaderPage()
            } else if (this.importVisible && this.isLoggedIn && this.isAdmin) {
                this.NovelImportPage()
            } else if (let Some(n) <- this.detailNovel) {
                this.DetailPage(n)
            } else {
                Tabs(barPosition: BarPosition.End) {
                    TabContent() {
                        HomeTab()
                    }.tabBar("阅读")
                    TabContent() {
                        MineTab()
                    }.tabBar("我的")
                }
                .barHeight(56)
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFF2F2F7)
        .onAppear({
            =>
            this.loadReaderSettings()
            this.loadAll()
        })
    }

    @Builder
    func NovelImportPage() {
        Column(space: 14) {
            // Header
            Row {
                Button("返回")
                    .fontSize(14)
                    .fontColor(0xFF315746)
                    .backgroundColor(0xFFE5EDE7)
                    .borderRadius(12)
                    .height(40)
                    .onClick({ _ =>
                        if (!this.importBusy) {
                            this.importVisible = false
                        }
                    })

                Text("导入小说")
                    .fontSize(20)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0xFF283A30)
            }
            .width(100.percent)
            .justifyContent(FlexAlign.SpaceBetween)

            // Introduction
            Column(space: 6) {
                Text("让故事，进入你的书架")
                    .fontSize(22)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0xFF283A30)

                Text("导入本地小说，开启 AI 智能阅读体验。")
                    .fontSize(13)
                    .fontColor(0xFF657369)

                Text("支持 TXT 格式 · 最大 10MB")
                    .fontSize(12)
                    .fontColor(0xFF657369)
            }
            .width(100.percent)
            .padding(16)
            .backgroundColor(0xFFEAF0EA)
            .borderRadius(16)

            // File selection card
            Column(space: 12) {
                Row(space: 10) {
                    Text("01")
                        .fontSize(12)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0xFF315746)
                        .backgroundColor(0xFFE5EDE7)
                        .padding(8)
                        .borderRadius(8)

                    Text("选择小说文件")
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0xFF283A30)
                }

                if (this.importFileName.size > 0) {
                    Column(space: 8) {
                        Row(space: 12) {
                            Text("TXT")
                                .fontSize(20)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(0xFF315746)
                                .backgroundColor(0xFFE5EDE7)
                                .padding(12)
                                .borderRadius(10)

                            Column(space: 4) {
                                Text("文件已选择")
                                    .fontSize(13)
                                    .fontColor(0xFF657369)

                                Text(this.importFileName)
                                    .fontSize(15)
                                    .fontWeight(FontWeight.Bold)
                                    .fontColor(0xFF283A30)
                            }
                            .layoutWeight(1)
                        }
                        .width(100.percent)

                        Text("文件已就绪，确认书名后即可导入。")
                            .fontSize(12)
                            .fontColor(0xFF315746)

                        Button("取消选择")
                            .fontSize(13)
                            .fontColor(0xFF657369)
                            .backgroundColor(0xFFF0F0EC)
                            .borderRadius(10)
                            .onClick({ _ =>
                                if (!this.importBusy) {
                                    this.importUri = ""
                                    this.importFileName = ""
                                    this.importError = ""
                                }
                            })
                    }
                } else {
                    Column(space: 8) {
                        Text("尚未选择文件")
                            .fontSize(16)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0xFF283A30)

                        Text("从设备文件管理器中选择 TXT 小说。")
                            .fontSize(12)
                            .fontColor(0xFF89938A)
                    }
                    .padding(16)
                    .width(100.percent)
                    .backgroundColor(0xFFF5F5F0)
                    .borderRadius(12)
                }

                Button(
                    if (this.importFileName.size > 0) {
                        "重新选择文件"
                    } else {
                        "＋ 选择本地 TXT 文件"
                    }
                )
                    .width(100.percent)
                    .height(46)
                    .fontSize(15)
                    .fontColor(0xFF315746)
                    .backgroundColor(0xFFE5EDE7)
                    .borderRadius(12)
                    .onClick({ _ => this.testDocumentPicker() })
            }
            .width(100.percent)
            .padding(16)
            .backgroundColor(Color.White)
            .borderRadius(16)

            // Book information card
            Column(space: 12) {
                Row(space: 10) {
                    Text("02")
                        .fontSize(12)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0xFF315746)
                        .backgroundColor(0xFFE5EDE7)
                        .padding(8)
                        .borderRadius(8)

                    Text("完善书籍信息")
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0xFF283A30)
                }

                Text("书籍名称")
                    .fontSize(13)
                    .fontColor(0xFF657369)

                TextInput(
                    placeholder: "请输入小说名称",
                    text: this.importTitle
                )
                    .height(46)
                    .padding(10)
                    .backgroundColor(0xFFF5F5F0)
                    .borderRadius(10)
                    .onChange({ value: String =>
                        this.importTitle = value
                    })

                Text("作者（选填）")
                    .fontSize(13)
                    .fontColor(0xFF657369)

                TextInput(
                    placeholder: "请输入作者名称",
                    text: this.importAuthor
                )
                    .height(46)
                    .padding(10)
                    .backgroundColor(0xFFF5F5F0)
                    .borderRadius(10)
                    .onChange({ value: String =>
                        this.importAuthor = value
                    })
            }
            .width(100.percent)
            .padding(16)
            .backgroundColor(Color.White)
            .borderRadius(16)

            // Error message
            if (this.importError.size > 0) {
                Text(this.importError)
                    .fontSize(13)
                    .fontColor(0xFFB42318)
                    .padding(12)
                    .width(100.percent)
                    .backgroundColor(0xFFFFF0EF)
                    .borderRadius(10)
            }

            // AI explanation
            Column(space: 5) {
                Text("AI 自动构建知识库")
                    .fontSize(14)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0xFF315746)

                Text("导入成功后，系统将自动识别章节并启动知识库构建。")
                    .fontSize(12)
                    .fontColor(0xFF657369)
            }
            .width(100.percent)

            // Submit
            Button(
                if (this.importBusy) {
                    "正在导入，请勿重复提交"
                } else {
                    "导入并构建知识库"
                }
            )
                .width(100.percent)
                .height(52)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
                .backgroundColor(0xFF315746)
                .borderRadius(14)
                .onClick({ _ => this.submitNovelImport() })
        }
        .padding(left: 16, right: 16, top: 18, bottom: 20)
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFF8F6F0)
    }

    @Builder
    func HomeTab() {
        Column {
            // Minimal UI V1
            Row {
                Text("悦读")
                    .fontSize(28)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0xFF283A30)
                    .layoutWeight(1)
                if (this.isLoggedIn && this.isAdmin) {
                    Button("+ 导入小说")
                        .fontSize(13)
                        .backgroundColor(0xFF315746)
                        .onClick({ _ => this.importVisible = true })
                }
            }
            .width(100.percent)
            .alignItems(VerticalAlign.Center)
            .padding(left: 20, right: 20, top: 18, bottom: 12)

            if (this.importMessage.size > 0) {
                Text(this.importMessage)
                    .fontSize(12)
                    .fontColor(0xFF315746)
                    .padding(8)
            }

            Row(space: 6) {
                Search(value: this.searchText, placeholder: "搜索书名或作者")
                    .searchButton("搜索")
                    .height(44)
                    .textFont(size: 16)
                    .backgroundColor(0xFFEDEFE8)
                    .borderRadius(18)
                    .layoutWeight(1)
                    .onChange({ value: String => this.searchText = value })
                    .onSubmit({ value: String => this.onSearchSubmit(value) })

                if (this.trimmedKeyword().size > 0) {
                    Text("清除")
                        .fontSize(13)
                        .fontColor(0xFF315746)
                        .padding(left: 4, right: 4)
                        .onClick({ _ => this.clearSearch() })
                }
            }
            .width(100.percent)
            .padding(left: 20, right: 20, bottom: 16)
            .alignItems(VerticalAlign.Center)

            Scroll {
                Row(space: 8) {
                    ForEach(this.categories, itemGeneratorFunc: { item: String, _: Int64 =>
                        Text(item)
                            .fontSize(14)
                            .fontWeight(if (item == this.selectedCategory) { FontWeight.Bold } else { FontWeight.Normal })
                            .fontColor(if (item == this.selectedCategory) { Color.White } else { Color(0xFF657369) })
                            .padding(top: 6, bottom: 6, left: 14, right: 14)
                            .backgroundColor(if (item == this.selectedCategory) { Color(0xFF315746) } else { Color(0xFFEDEFE8) })
                            .borderRadius(20)
                            .onClick({ _ => this.selectCategory(item) })
                    })
                }
                .padding(left: 20, right: 20)
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width(100.percent)

            if (this.loading) {
                Column {
                    Text("正在加载小说数据…")
                        .fontSize(14)
                        .fontColor(0xFF89938A)
                }
                .width(100.percent)
                .height(100.percent)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .layoutWeight(1)
            } else if (this.loadFailed) {
                Column {
                    Text("网络请求失败")
                        .fontSize(16)
                        .fontColor(0xFF283A30)
                    Text("请确认本地小说站点已在 ${NovelApi.baseUrl} 启动")
                        .fontSize(12)
                        .fontColor(0xFF89938A)
                        .margin(top: 6)
                    Button("重新加载")
                        .fontSize(14)
                        .backgroundColor(0xFF315746)
                        .margin(top: 16)
                        .onClick({ _ => this.loadAll() })
                }
                .width(100.percent)
                .height(100.percent)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .layoutWeight(1)
            } else if (this.filteredNovels().size == 0) {
                Column {
                    Text("没有找到相关作品")
                        .fontSize(16)
                        .fontColor(0xFF283A30)
                    Text(this.emptyHintText())
                        .fontSize(12)
                        .fontColor(0xFF89938A)
                        .margin(top: 6)
                    Button("清除筛选")
                        .fontSize(14)
                        .backgroundColor(0xFF315746)
                        .margin(top: 16)
                        .onClick({ _ => this.resetFilter() })
                }
                .width(100.percent)
                .height(100.percent)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .layoutWeight(1)
            } else {
                Grid {
                    ForEach(this.filteredNovels(), itemGeneratorFunc: { item: Novel, _: Int64 =>
                        GridItem() {
                            this.NovelCard(item)
                        }
                    }, keyGeneratorFunc: { item: Novel, _: Int64 => "${item.id}" })
                }
                .columnsTemplate("1fr 1fr")
                .columnsGap(16)
                .rowsGap(18)
                .padding(20)
                .backgroundColor(Color.Transparent)
                .layoutWeight(1)
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFF8F6F0)
    }

    @Builder
    func NovelCard(novel: Novel) {
        Column {
            Column(space: 8) {
                Text(novel.category)
                    .fontSize(10)
                    .fontColor(0xFFE5DDCB)

                Text(novel.title)
                    .fontSize(23)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0xFFFFF8E7)
                    .maxLines(2)

                Text("——")
                    .fontSize(12)
                    .fontColor(0xFFE5DDCB)

                Text("${novel.author} 著")
                    .fontSize(11)
                    .fontColor(0xFFF1E9D9)
            }
            .width(100.percent)
            .height(190)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .backgroundColor(Color(FormatUtil.hexToArgb(novel.coverEnd)))
            .borderRadius(9)

            Text(novel.title)
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(0xFF283A30)
                .maxLines(1)
                .margin(top: 10)
                .width(100.percent)

            Text("${novel.author} 著")
                .fontSize(12)
                .fontColor(0xFF778279)
                .margin(top: 2)
                .width(100.percent)

            Text(FormatUtil.formatWordCount(novel.wordCount))
                .fontSize(12)
                .fontColor(0xFF778279)
                .margin(top: 2)
                .width(100.percent)
        }
        .width(100.percent)
        .padding(4)
        .backgroundColor(Color.Transparent)
        .borderRadius(12)
        .onClick({ _ => this.openDetail(novel) })
    }

    @Builder
    func DetailPage(novel: Novel) {
        Column {
            Row {
                Button("返回")
                    .fontSize(14)
                    .backgroundColor(Color.Transparent)
                    .fontColor(0xFF283A30)
                    .onClick({ _ => this.closeDetail() })
                Text("书籍详情")
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0xFF283A30)
            }
            .width(100.percent)
            .padding(left: 16, right: 16, top: 10, bottom: 10)
            .alignItems(VerticalAlign.Center)
            .justifyContent(FlexAlign.SpaceBetween)
            .backgroundColor(0xFFF8F6F0)

            Scroll {
                Column {
                    Row(space: 18) {

                        Column(space: 8) {

                            Text(novel.category)
                                .fontSize(10)
                                .fontColor(0xFFE5DDCB)

                            Text(novel.title)
                                .fontSize(22)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(0xFFFFF8E7)
                                .maxLines(3)

                            Text("——")
                                .fontSize(12)
                                .fontColor(0xFFE5DDCB)

                            Text("${novel.author} 著")
                                .fontSize(11)
                                .fontColor(0xFFF1E9D9)
                                .maxLines(1)
                        }
                        .width(112)
                        .height(152)
                        .padding(8)
                        .justifyContent(FlexAlign.Center)
                        .alignItems(HorizontalAlign.Center)
                        .backgroundColor(
                            Color(FormatUtil.hexToArgb(novel.coverEnd))
                        )
                        .borderRadius(10)

                        Column(space: 8) {

                            Text(novel.title)
                                .fontSize(26)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(0xFF283A30)
                                .maxLines(3)

                            Text("${novel.author} 著")
                                .fontSize(14)
                                .fontColor(0xFF657369)

                            Text(novel.category)
                                .fontSize(12)
                                .fontColor(0xFF315746)
                                .backgroundColor(0xFFE9F0EB)
                                .padding(left: 10, right: 10,
                                         top: 5, bottom: 5)
                                .borderRadius(12)

                            Text("全书字数")
                                .fontSize(11)
                                .fontColor(0xFF89938A)
                                .margin(top: 4)

                            Text(FormatUtil.formatWordCount(novel.wordCount))
                                .fontSize(18)
                                .fontWeight(FontWeight.Bold)
                                .fontColor(0xFF315746)
                        }
                        .layoutWeight(1)
                        .alignItems(HorizontalAlign.Start)

                    }
                    .width(100.percent)
                    .padding(20)
                    .alignItems(VerticalAlign.Center)
                    .backgroundColor(Color.White)
                    .borderRadius(20)
                    .margin(top: 8, bottom: 8)

                    Button("开始阅读")
                        .fontSize(16)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(Color.White)
                        .backgroundColor(0xFF315746)
                        .borderRadius(14)
                        .height(48)
                        .width(100.percent)
                        .margin(top: 10)
                        .onClick({ _ => this.openContents(novel) })

                    Row(space: 12) {

                        if (this.isLoggedIn) {

                            Button(if (this.readerSaveBusy) {
                                "正在同步进度..."
                            } else {
                                "继续阅读"
                            })
                                .fontSize(14)
                                .fontColor(0xFF315746)
                                .backgroundColor(0xFFE5EDE7)
                                .borderRadius(14)
                                .height(46)
                                .layoutWeight(1)
                                .onClick({ _ => this.resumeReading(novel) })
                        }

                        Button(if (this.isInShelf(novel.id)) {
                            "已在书架"
                        } else {
                            "加入书架"
                        })
                            .fontSize(14)
                            .fontColor(0xFF315746)
                            .backgroundColor(if (this.isInShelf(novel.id)) {
                                Color(0xFFE5EDE7)
                            } else {
                                Color.White
                            })
                            .borderRadius(14)
                            .height(46)
                            .layoutWeight(1)
                            .onClick({ _ => this.toggleShelf(novel) })

                    }
                    .width(100.percent)
                    .margin(top: 12)

                    if (this.isLoggedIn && this.isAdmin) {

                        if (this.deleteConfirmId == novel.id) {

                            Column(space: 10) {

                                Text("确认删除《${novel.title}》？")
                                    .fontSize(16)
                                    .fontWeight(FontWeight.Bold)
                                    .fontColor(0xFFB42318)

                                Text("删除后所有用户将无法从书库访问本书，AI知识库仍会保留。")
                                    .fontSize(13)
                                    .fontColor(0xFF636366)

                                Row(space: 12) {

                                    Button("取消")
                                        .layoutWeight(1)
                                        .backgroundColor(0xFFE5E5EA)
                                        .fontColor(0xFF333333)
                                        .onClick({ _ =>
                                            if (!this.deleteBusy) {
                                                this.deleteConfirmId = 0
                                                this.deleteError = ""
                                            }
                                        })

                                    Button(if (this.deleteBusy) {
                                        "删除中..."
                                    } else {
                                        "确认删除"
                                    })
                                        .layoutWeight(1)
                                        .backgroundColor(0xFFD92D20)
                                        .fontColor(Color.White)
                                        .onClick({ _ =>
                                            this.submitNovelDelete(novel)
                                        })
                                }

                                if (this.deleteError.size > 0) {
                                    Text(this.deleteError)
                                        .fontSize(13)
                                        .fontColor(0xFFFF3B30)
                                }

                            }
                            .padding(16)
                            .margin(top: 12)
                            .backgroundColor(0xFFFFF1F0)
                            .borderRadius(12)
                            .width(100.percent)

                        } else {

                            Button("删除小说（管理员）")
                                .fontSize(14)
                                .fontColor(0xFFD92D20)
                                .backgroundColor(0xFFFFF1F0)
                                .margin(top: 12)
                                .width(100.percent)
                                .onClick({ _ =>
                                    this.deleteConfirmId = novel.id
                                    this.deleteError = ""
                                })
                        }
                    }



                    Column {
                        Text("内容简介")
                            .fontSize(18)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0xFF283A30)
                        Text(novel.desc)
                            .width(100.percent)
                            .fontSize(14)
                            .fontColor(0xFF657369)
                            .lineHeight(22)
                            .margin(top: 8)
                    }
                    .padding(20)
                    .alignItems(HorizontalAlign.Start)
                    .backgroundColor(Color.White)
                    .borderRadius(20)
                    .margin(top: 12)
                    .width(100.percent)

                    Column {
                        Text("书友评论")
                            .fontSize(18)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0xFF283A30)
                        Row {
                            TextInput(placeholder: "分享你的阅读感受...", text: this.commentText)
                                .backgroundColor(0xFFF2F4EF)
                                .borderRadius(12)
                                .layoutWeight(1)
                                .onChange({ value: String => this.commentText = value })
                            Button("发布")
                                .fontColor(Color.White)
                                .backgroundColor(0xFF315746)
                                .borderRadius(12)
                                .margin(left: 8)
                                .onClick({ _ => this.submitComment(novel.id) })
                        }
                        .margin(top: 8)
                        if (this.commentError.size > 0) {
                            Text(this.commentError)
                                .fontSize(12)
                                .fontColor(0xFFFF3B30)
                                .margin(top: 4)
                        }
                        Column {
                            ForEach(this.comments, itemGeneratorFunc: { item: Comment, _: Int64 =>
                                Column {
                                    Text("${item.username} · ${item.createdAt}")
                                        .fontSize(11)
                                        .fontColor(0xFF89938A)
                                    Text(item.content)
                                        .fontSize(13)
                                        .fontColor(0xFF283A30)
                                        .margin(top: 4)
                                }
                                .width(100.percent)
                                .padding(8)
                                .backgroundColor(0xFFF8F6F0)
                                .borderRadius(8)
                                .margin(top: 8)
                            }, keyGeneratorFunc: { item: Comment, _: Int64 => "${item.id}" })
                        }
                        .margin(top: 8)
                    }
                    .padding(20)
                    .alignItems(HorizontalAlign.Start)
                    .backgroundColor(Color.White)
                    .borderRadius(20)
                    .margin(top: 12, bottom: 24)
                    .width(100.percent)
                }
                .width(100.percent)
                .padding(left: 16, right: 16, top: 12)
            }
            .width(100.percent)
            .layoutWeight(1)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFF8F6F0)
    }

    @Builder
    func ContentsPage() {
        Column {
            Row {
                Button("返回")
                    .fontSize(14)
                    .fontColor(0xFF315746)
                    .backgroundColor(0xFFE5EDE7)
                    .borderRadius(12)
                    .height(36)
                    .onClick({ _ => this.closeReader() })
                Text("${this.readerBookTitle} · 目录")
                    .fontSize(18)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0xFF283A30)
                Text("${this.readerChapters.size}回")
                    .fontSize(12)
                    .fontColor(0xFF657369)
            }
            .width(100.percent)
            .padding(left: 16, right: 16, top: 14, bottom: 14)
            .justifyContent(FlexAlign.SpaceBetween)
            if (this.readerLoading) {
                Text("正在加载目录…").padding(20)
            } else if (this.readerError.size > 0) {
                Text(this.readerError).padding(20)
                Button("重新加载")
                    .fontColor(Color.White)
                    .backgroundColor(0xFF315746)
                    .borderRadius(12)
                    .onClick({ _ => this.loadContents() })
            } else {
                Scroll {
                    Column {
                        ForEach(this.readerChapters, itemGeneratorFunc: { item: ReaderChapter, position: Int64 =>
                            Row {
                                Text(item.title)
                                    .fontSize(15)
                                    .fontColor(0xFF283A30)
                                    .layoutWeight(1)
                                    .lineHeight(23)
                                Text("›")
                                    .fontSize(20)
                                    .fontColor(0xFF89938A)
                            }
                            .width(100.percent)
                            .padding(left: 16, right: 14, top: 12, bottom: 12)
                            .backgroundColor(Color.White)
                            .borderRadius(12)
                            .margin(bottom: 5)
                            .onClick({ _ => this.openChapter(position) })
                        }, keyGeneratorFunc: { item: ReaderChapter, _: Int64 => "${item.chapterNo}" })
                    }
                    .width(100.percent)
                    .padding(left: 14, right: 14, top: 4, bottom: 12)
                }
                .width(100.percent)
                .layoutWeight(1)
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFF8F6F0)
    }

    @Builder
    func ReaderPage() {
        Column {
            Row {
                Button("目录")
                    .fontSize(14)
                    .fontColor(0xFF315746)
                    .backgroundColor(0xFFE5EDE7)
                    .borderRadius(12)
                    .height(36)
                    .onClick({ _ => this.returnToContents() })
                Text(this.readerBookTitle)
                    .fontSize(18)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0xFF283A30)
                Text("${this.readerIndex + 1}/${this.readerChapters.size}")
                    .fontSize(12)
                    .fontColor(0xFF657369)
            }
            .width(100.percent)
            .padding(left: 16, right: 16, top: 12, bottom: 12)
            .justifyContent(FlexAlign.SpaceBetween)
            if (this.readerLoading) {
                Column {
                    Text("正在加载正文…").padding(20)
                }.layoutWeight(1)
            } else if (this.readerError.size > 0) {
                Column {
                    Text(this.readerError).padding(20)
                    Button("重新加载")
                        .fontColor(Color.White)
                        .backgroundColor(0xFF315746)
                        .borderRadius(12)
                        .onClick({ _ => this.openChapter(this.readerIndex) })
                }.layoutWeight(1)
            } else {
                Scroll(this.readerScroller) {
                    Column {
                        Text(this.readerContent)
                            .fontSize(this.readerFontSize)
                            .lineHeight(
                                Float64(this.readerFontSize) *
                                Float64(this.readerLineTenths) / 10.0
                            )
                            .fontColor(0xFF393B32)
                            .width(100.percent)
                    }
                    .width(100.percent)
                    .padding(left: 22, right: 22, top: 16, bottom: 24)
                    .onAreaChange({ _: Area, area: Area =>
                        this.readerContentHeight = area.height.value
                        this.restoreReaderPosition()
                    })
                }
                .width(100.percent)
                .layoutWeight(1)
                .onAreaChange({ _: Area, area: Area =>
                    this.readerViewportHeight = area.height.value
                    this.restoreReaderPosition()
                })
                .onScrollStop({
                    => this.saveReaderPosition()
                })
            }

            if (this.readerSettingsVisible) {
            Row(space: 8) {
                Text("字号 ${this.readerFontSize}")
                    .fontSize(13)
                    .fontColor(0xFF657369)
                    .layoutWeight(1)

                Button("A-")
                    .backgroundColor(0xFFE5EDE7)
                    .fontColor(0xFF315746)
                    .borderRadius(10)
                    .fontSize(14)
                    .width(58)
                    .height(32)
                    .onClick({ _ =>
                        this.adjustReaderFont(-2)
                    })

                Button("A+")
                    .backgroundColor(0xFFE5EDE7)
                    .fontColor(0xFF315746)
                    .borderRadius(10)
                    .fontSize(14)
                    .width(58)
                    .height(32)
                    .onClick({ _ =>
                        this.adjustReaderFont(2)
                    })

                Button("默认")
                    .backgroundColor(0xFFE5EDE7)
                    .fontColor(0xFF315746)
                    .borderRadius(10)
                    .fontSize(13)
                    .width(58)
                    .height(32)
                    .onClick({ _ =>
                        this.resetReaderSettings()
                    })
            }
            .width(100.percent)
            .padding(8)

            Row(space: 8) {
                Text("行距 ${Float64(this.readerLineTenths) / 10.0}")
                    .fontSize(13)
                    .fontColor(0xFF657369)
                    .layoutWeight(1)

                Button("减少")
                    .backgroundColor(0xFFE5EDE7)
                    .fontColor(0xFF315746)
                    .borderRadius(10)
                    .fontSize(13)
                    .width(76)
                    .height(32)
                    .onClick({ _ =>
                        this.adjustReaderLine(-1)
                    })

                Button("增加")
                    .backgroundColor(0xFFE5EDE7)
                    .fontColor(0xFF315746)
                    .borderRadius(10)
                    .fontSize(13)
                    .width(76)
                    .height(32)
                    .onClick({ _ =>
                        this.adjustReaderLine(1)
                    })
            }
            .width(100.percent)
            .padding(8)

            if (this.readerSettingsError.size > 0) {
                Text(this.readerSettingsError)
                    .fontSize(12)
                    .fontColor(0xFFFF3B30)
            }

            }

            Row(space: 8) {
                Text(this.readerProgressStatus)
                    .fontSize(12)
                    .fontColor(0xFF89938A)
                    .layoutWeight(1)

                if (!this.readerLoading && this.readerError.size == 0) {
                    Button("AI助手")
                        .fontSize(12)
                        .width(76)
                        .height(32)
                        .borderRadius(12)
                        .backgroundColor(0xFF315746)
                        .fontColor(Color.White)
                        .onClick({ _ => this.openAiChat() })
                }

                Button(if (this.readerSettingsVisible) {
                    "收起设置"
                } else {
                    "阅读设置"
                })
                    .fontSize(12)
                    .width(88)
                    .height(32)
                    .borderRadius(12)
                    .backgroundColor(0xFFE5EDE7)
                    .fontColor(0xFF315746)
                    .onClick({ _ =>
                        this.readerSettingsVisible =
                            !this.readerSettingsVisible
                    })
            }
            .width(100.percent)
            .padding(left: 14, right: 14, top: 6, bottom: 4)

            Row(space: 12) {
                Button("上一回")
                    .layoutWeight(1)
                    .fontSize(15)
                    .fontColor(0xFF315746)
                    .backgroundColor(0xFFE5EDE7)
                    .borderRadius(14)
                    .height(42)
                    .onClick({ _ =>
                        if (!this.readerLoading && this.readerIndex > 0) {
                            this.openChapter(this.readerIndex - 1)
                        }
                    })
                Button("下一回")
                    .layoutWeight(1)
                    .fontSize(15)
                    .fontColor(Color.White)
                    .backgroundColor(0xFF315746)
                    .borderRadius(14)
                    .height(42)
                    .onClick({ _ =>
                        if (!this.readerLoading && this.readerIndex + 1 < this.readerChapters.size) {
                            this.openChapter(this.readerIndex + 1)
                        }
                    })
            }
            .width(100.percent)
            .padding(12)
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFF8F6EE)
    }

    @Builder
    func AiSourcePage() {

        Column {

            Row(space: 8) {

                Button("返回对话")
                    .fontSize(14)
                    .backgroundColor(Color.Transparent)
                    .fontColor(0xFF345B49)
                    .onClick({
                        _ => this.closeAiSource()
                    })

                Column {

                    Text("来源原文")
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0xFF1C1C1E)

                    Text(this.readerBookTitle + " · 第${this.aiSourceChapter}章")
                        .fontSize(12)
                        .fontColor(0xFF8E8E93)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
            }
            .width(100.percent)
            .padding(12)
            .backgroundColor(Color.White)

            Text("知识库版本原文，仅供查阅，不改变当前阅读进度。")
                .fontSize(12)
                .fontColor(0xFF636366)
                .padding(12)
                .width(100.percent)

            if (this.aiSourceLoading) {

                Column {
                    Text("正在加载来源原文…")
                        .fontSize(15)
                        .padding(20)
                }
                .width(100.percent)
                .layoutWeight(1)

            } else if (this.aiSourceError.size > 0) {

                Column {
                    Text(this.aiSourceError)
                        .fontSize(14)
                        .padding(20)
                }
                .width(100.percent)
                .layoutWeight(1)

            } else {

                Scroll {

                    Column(space: 16) {

                        Text(this.aiSourceTitle)
                            .fontSize(20)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0xFF1C1C1E)
                            .width(100.percent)

                        Text(this.aiSourceContent)
                            .fontSize(this.readerFontSize)
                            .lineHeight(
                                Float64(this.readerFontSize) *
                                Float64(this.readerLineTenths) / 10.0
                            )
                            .fontColor(0xFF1C1C1E)
                            .width(100.percent)
                    }
                    .padding(20)
                    .width(100.percent)
                    .alignItems(HorizontalAlign.Start)
                }
                .width(100.percent)
                .layoutWeight(1)

                if (this.aiSourceLocalChapter > 0) {

                    Column(space: 5) {

                        Text("已匹配阅读器中的第${this.aiSourceLocalChapter}回")
                            .fontSize(12)
                            .fontColor(0xFF636366)

                        Button("在阅读器中打开对应回目")
                            .fontSize(15)
                            .fontColor(Color.White)
                            .backgroundColor(0xFF345B49)
                            .width(100.percent)
                            .onClick({
                                _ => this.jumpToLocalSource()
                            })
                    }
                    .padding(12)
                    .width(100.percent)

                } else {

                    Text("两套小说版本或回目不同，暂不提供本地跳转。")
                        .fontSize(12)
                        .fontColor(0xFF8E8E93)
                        .padding(12)
                        .width(100.percent)
                }
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(Color.White)
    }

    @Builder
    func AiChatPage() {
        Column {
            Row(space: 8) {
                Button("返回")
                    .fontSize(14)
                    .backgroundColor(Color.Transparent)
                    .fontColor(0xFF345B49)
                    .onClick({ _ => this.closeAiChat() })
                Column {
                    Text("AI 阅读助手")
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0xFF1C1C1E)
                    Text(this.readerBookTitle + " · 全书知识库")
                        .fontSize(12)
                        .fontColor(0xFF8E8E93)
                }
                .layoutWeight(1)
                .alignItems(HorizontalAlign.Start)
                Button("新对话")
                    .fontSize(13)
                    .backgroundColor(0xFFE7EEE9)
                    .fontColor(0xFF345B49)
                    .onClick({ _ =>
                        if (!this.aiBusy) { this.resetAiChat() }
                    })
            }
            .padding(12)
            .width(100.percent)
            .backgroundColor(Color.White)

            Text("AI 根据小说知识库回答，可能包含后续情节。")
                .fontSize(11)
                .fontColor(0xFF8E8E93)
                .padding(8)
                .width(100.percent)

            if (!this.isLoggedIn || AuthStore.token.size == 0) {
                Column {
                    Text("登录后使用 AI 阅读助手")
                        .fontSize(17)
                        .fontWeight(FontWeight.Bold)
                    Text("请返回阅读器，在我的页面登录账号。")
                        .fontSize(13)
                        .fontColor(0xFF8E8E93)
                        .margin(top: 10)
                }
                .layoutWeight(1)
                .width(100.percent)
                .justifyContent(FlexAlign.Center)
            } else if (!this.aiBookSupported()) {
                Column(space: 12) {
                    Text(this.knowledgeLabel())
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                    if (this.knowledgeTotal > 0) {
                        Text("已分析 ${this.knowledgeCompleted} / ${this.knowledgeTotal} 章")
                            .fontSize(14)
                            .fontColor(0xFF345B49)
                    }
                    Text("知识库构建期间仍可正常阅读。")
                        .fontSize(13)
                        .fontColor(0xFF8E8E93)
                    if (this.knowledgeError.size > 0) {
                        Text(this.knowledgeError).fontSize(13).fontColor(0xFFFF3B30)
                    }
                    if (this.canStartKnowledge()) {
                        Button("构建 / 重试知识库")
                            .backgroundColor(0xFF345B49)
                            .onClick({ _ => this.refreshKnowledge(true) })
                    }
                    Button("刷新进度")
                        .onClick({ _ => this.refreshKnowledge(false) })
                }
                .padding(16)
                .layoutWeight(1)
                .width(100.percent)
                .justifyContent(FlexAlign.Center)
            } else {
                Scroll(this.aiScroller) {
                    Column(space: 12) {
                        if (this.aiMessages.size == 0) {
                            Column(space: 8) {
                                Text("关于这本书，你想了解什么？")
                                    .fontSize(19)
                                    .fontWeight(FontWeight.Bold)
                                    .fontColor(0xFF345B49)
                                Text("可以询问人物关系、剧情发展、人物经历等，助手会根据小说知识库回答。")
                                    .fontSize(14)
                                    .fontColor(0xFF636366)
                                    .lineHeight(23)
                            }
                            .width(100.percent)
                            .alignItems(HorizontalAlign.Start)
                            .padding(18)
                            .borderRadius(14)
                            .backgroundColor(Color.White)
                        }
                        ForEach(this.aiMessages, itemGeneratorFunc: { item: AiChatMessage, _: Int64 =>
                            if (item.fromUser) {
                                Row {
                                    Column(space: 5) {
                                        Text("你")
                                            .fontSize(11)
                                            .fontColor(0xFF345B49)
                                        Text(item.content)
                                            .fontSize(15)
                                            .fontColor(0xFF1C1C1E)
                                            .lineHeight(24)
                                            .width(100.percent)
                                    }
                                    .alignItems(HorizontalAlign.Start)
                                    .padding(12)
                                    .width(84.percent)
                                    .backgroundColor(0xFFDFEBE2)
                                    .borderRadius(14)
                                }
                                .width(100.percent)
                                .justifyContent(FlexAlign.End)
                            } else {
                                Row {
                                    Column(space: 6) {
                                        Text("AI 阅读助手")
                                            .fontSize(12)
                                            .fontWeight(FontWeight.Bold)
                                            .fontColor(0xFF345B49)
                                        Text {
                                            ForEach(item.markdownSpans, itemGeneratorFunc: { part: AiMarkdownSpan, _: Int64 =>
                                                Span(part.content)
                                                    .fontSize(part.fontSize)
                                                    .fontWeight(if (part.bold) { FontWeight.Bold } else { FontWeight.Normal })
                                                    .fontColor(0xFF1C1C1E)
                                            }, keyGeneratorFunc: { _: AiMarkdownSpan, pos: Int64 => "${pos}" })
                                        }
                                        .fontSize(15)
                                        .fontColor(0xFF1C1C1E)
                                        .lineHeight(24)
                                        .width(100.percent)
                                        if (item.sources.size > 0) {

                                            Text("相关原文章节")
                                                .fontSize(12)
                                                .fontWeight(FontWeight.Bold)
                                                .fontColor(0xFF345B49)
                                                .width(100.percent)

                                            ForEach(
                                                item.sources.split("、"),
                                                itemGeneratorFunc: {
                                                    chapterKey: String, _: Int64 =>

                                                    Button("第${chapterKey}章  查看原文 >")
                                                        .fontSize(13)
                                                        .fontColor(0xFF345B49)
                                                        .backgroundColor(0xFFEDF3EF)
                                                        .borderRadius(8)
                                                        .width(100.percent)
                                                        .onClick({
                                                            _ => this.openAiSource(chapterKey)
                                                        })

                                                },
                                                keyGeneratorFunc: {
                                                    _: String, pos: Int64 => "${pos}"
                                                }
                                            )
                                        }
                                    }
                                    .alignItems(HorizontalAlign.Start)
                                    .padding(12)
                                    .width(92.percent)
                                    .backgroundColor(Color.White)
                                    .borderRadius(14)
                                }
                                .width(100.percent)
                                .justifyContent(FlexAlign.Start)
                            }
                        }, keyGeneratorFunc: { item: AiChatMessage, _: Int64 => "${item.id}" })
                        if (this.aiBusy) {
                            Row {
                                Column(space: 6) {

                                    Text("AI 阅读助手")
                                        .fontSize(12)
                                        .fontWeight(FontWeight.Bold)
                                        .fontColor(0xFF345B49)

                                    if (this.aiStreamText.size == 0) {

                                        Text("正在检索小说知识…")
                                            .fontSize(14)
                                            .fontColor(0xFF636366)

                                    } else {

                                        Text(this.aiStreamText + "▍")
                                            .fontSize(15)
                                            .fontColor(0xFF1C1C1E)
                                            .lineHeight(24)
                                            .width(100.percent)
                                    }

                                    Text("正在生成回答…")
                                        .fontSize(11)
                                        .fontColor(0xFF8E8E93)
                                }
                                .alignItems(HorizontalAlign.Start)
                                .padding(12)
                                .width(92.percent)
                                .backgroundColor(Color.White)
                                .borderRadius(14)
                            }
                            .width(100.percent)
                            .justifyContent(FlexAlign.Start)
                        }
                    }
                    .width(100.percent)
                    .padding(12)
                    .onAreaChange({ _: Area, area: Area =>
                        this.aiContentHeight = area.height.value
                        this.scrollAiToLatest()
                    })
                }
                .width(100.percent)
                .layoutWeight(1)
                .onAreaChange({ _: Area, area: Area =>
                    this.aiViewportHeight = area.height.value
                    this.scrollAiToLatest()
                })
                if (this.aiError.size > 0) {
                    Text(this.aiError)
                        .fontSize(12)
                        .fontColor(0xFFFF3B30)
                        .padding(8)
                        .width(100.percent)
                }
                Row(space: 8) {
                    TextInput(placeholder: "输入小说相关问题…", text: this.aiInput)
                        .layoutWeight(1)
                        .onChange({ value: String => this.aiInput = value })
                    Button(if (this.aiBusy) { "等待中" } else { "发送" })
                        .fontSize(14)
                        .backgroundColor(if (this.aiBusy) { Color(0xFF9EAAA3) } else { Color(0xFF345B49) })
                        .fontColor(Color.White)
                        .onClick({ _ => this.sendAiQuestion() })
                }
                .padding(12)
                .width(100.percent)
                .backgroundColor(Color.White)
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFF2F2F7)
    }

    @Builder
    func MineTab() {
        Column {
            Column {
                Column {
                    Text("阅")
                        .fontSize(32)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(Color.White)
                }
                .width(80)
                .height(80)
                .borderRadius(24)
                .justifyContent(FlexAlign.Center)
                .alignItems(HorizontalAlign.Center)
                .linearGradient(angle: 120.0,
                    colors: [(Color(0xFF315746), 0.0), (Color(0xFF648675), 1.0)],
                    repeating: false)

                Text(if (this.isLoggedIn) { this.username } else { "欢迎来到书房" })
                    .fontSize(24)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(0xFF283A30)
                    .margin(top: 10)

                Text(if (this.isLoggedIn) { "最近读过 ${this.recentNovels.size} 本书" } else { "在文字中，遇见更广阔的世界" })
                    .fontSize(12)
                    .fontColor(0xFF89938A)
                    .margin(top: 4)
            }
            .width(100.percent)
            .padding(top: 52, bottom: 32)
            .alignItems(HorizontalAlign.Center)

            if (!this.isLoggedIn) {
                Column {
                    if (this.showLogin) {
                        Text("账号登录")
                            .fontSize(23)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0xFF283A30)
                            .width(100.percent)

                        Text("开启你的专属阅读之旅")
                            .fontSize(13)
                            .fontColor(0xFF89938A)
                            .width(100.percent)
                            .margin(top: 6, bottom: 14)
                        Text("用户名")
                            .fontSize(13)
                            .fontColor(0xFF657369)
                            .width(100.percent)
                            .margin(top: 12, bottom: 6)
                        TextInput(placeholder: "请输入用户名", text: this.loginUsername)
                            .width(100.percent)
                            .height(48)
                            .borderRadius(12)
                            .backgroundColor(0xFFF2F4EF)
                            .fontSize(15)
                            .onChange({ value: String => this.loginUsername = value })
                        Text("密码")
                            .fontSize(13)
                            .fontColor(0xFF657369)
                            .width(100.percent)
                            .margin(top: 12, bottom: 6)
                        TextInput(placeholder: "请输入密码", text: this.loginPassword)
                            .width(100.percent)
                            .height(48)
                            .borderRadius(12)
                            .backgroundColor(0xFFF2F4EF)
                            .fontSize(15)
                            .onChange({ value: String => this.loginPassword = value })
                        Button("登录")
                            .width(100.percent)
                            .height(48)
                            .fontSize(16)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(Color.White)
                            .backgroundColor(0xFF315746)
                            .borderRadius(14)
                            .margin(top: 24)
                            .onClick({ _ => this.doLogin() })
                        Text("还没有账号？立即注册")
                            .fontSize(14)
                            .fontColor(0xFF315746)
                            .margin(top: 18, bottom: 4)
                            .onClick({ _ => this.switchToRegister() })
                    } else {
                        Text("创建账号")
                            .fontSize(23)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0xFF283A30)
                            .width(100.percent)

                        Text("建立属于自己的阅读书房")
                            .fontSize(13)
                            .fontColor(0xFF89938A)
                            .width(100.percent)
                            .margin(top: 6, bottom: 14)
                        Text("用户名")
                            .fontSize(13)
                            .fontColor(0xFF657369)
                            .width(100.percent)
                            .margin(top: 12, bottom: 6)
                        TextInput(placeholder: "请输入用户名", text: this.registerUsername)
                            .width(100.percent)
                            .height(48)
                            .borderRadius(12)
                            .backgroundColor(0xFFF2F4EF)
                            .fontSize(15)
                            .onChange({ value: String => this.registerUsername = value })
                        Text("密码")
                            .fontSize(13)
                            .fontColor(0xFF657369)
                            .width(100.percent)
                            .margin(top: 12, bottom: 6)
                        TextInput(placeholder: "请输入密码", text: this.registerPassword)
                            .width(100.percent)
                            .height(48)
                            .borderRadius(12)
                            .backgroundColor(0xFFF2F4EF)
                            .fontSize(15)
                            .onChange({ value: String => this.registerPassword = value })
                        Button("注册")
                            .width(100.percent)
                            .height(48)
                            .fontSize(16)
                            .fontWeight(FontWeight.Medium)
                            .fontColor(Color.White)
                            .backgroundColor(0xFF315746)
                            .borderRadius(14)
                            .margin(top: 24)
                            .onClick({ _ => this.doRegister() })
                        Text("已有账号？返回登录")
                            .fontSize(14)
                            .fontColor(0xFF315746)
                            .margin(top: 18, bottom: 4)
                            .onClick({ _ => this.switchToLogin() })
                    }
                    if (this.passwordChangeNotice.size > 0) {
                        Text(this.passwordChangeNotice)
                            .fontSize(13)
                            .fontColor(0xFF315746)
                            .margin(top: 8)
                    }
                    if (this.authError.size > 0) {
                        Text(this.authError)
                            .fontSize(12)
                            .fontColor(0xFFFF3B30)
                            .margin(top: 4)
                    }
                }
                .padding(24)
                .width(90.percent)
                .backgroundColor(Color.White)
                .borderRadius(24)
            } else {
                Button("修改密码")
                    .backgroundColor(0xFFF2F4EF)
                    .fontColor(0xFF315746)
                    .borderRadius(14)
                    .margin(left: 16, right: 16, bottom: 12)
                    .width(90.percent)
                    .height(46)
                    .onClick({ _ => this.openPasswordChange() })

                if (this.passwordChangeOpen) {
                    Column {
                        Text("修改密码")
                            .fontSize(20)
                            .fontWeight(FontWeight.Bold)
                            .fontColor(0xFF283A30)
                            .width(100.percent)

                        Text("当前密码")
                            .fontSize(13)
                            .fontColor(0xFF657369)
                            .width(100.percent)
                            .margin(top: 12, bottom: 6)

                        TextInput(placeholder: "请输入当前密码", text: this.changeOldPassword)
                            .width(100.percent)
                            .height(48)
                            .borderRadius(12)
                            .backgroundColor(0xFFF2F4EF)
                            .fontSize(15)
                            .onChange({ value: String => this.changeOldPassword = value })

                        Text("新密码")
                            .fontSize(13)
                            .fontColor(0xFF657369)
                            .width(100.percent)
                            .margin(top: 12, bottom: 6)

                        TextInput(placeholder: "请输入至少6位新密码", text: this.changeNewPassword)
                            .width(100.percent)
                            .height(48)
                            .borderRadius(12)
                            .backgroundColor(0xFFF2F4EF)
                            .fontSize(15)
                            .onChange({ value: String => this.changeNewPassword = value })

                        Text("确认新密码")
                            .fontSize(13)
                            .fontColor(0xFF657369)
                            .width(100.percent)
                            .margin(top: 12, bottom: 6)

                        TextInput(placeholder: "请再次输入新密码", text: this.changeConfirmPassword)
                            .width(100.percent)
                            .height(48)
                            .borderRadius(12)
                            .backgroundColor(0xFFF2F4EF)
                            .fontSize(15)
                            .onChange({ value: String => this.changeConfirmPassword = value })

                        if (this.passwordChangeError.size > 0) {
                            Text(this.passwordChangeError)
                                .fontSize(13)
                                .fontColor(0xFFFF3B30)
                                .margin(top: 8)
                        }

                        Button(if (this.passwordChangeBusy) { "修改中..." } else { "确认修改" })
                            .width(100.percent)
                            .height(46)
                            .fontColor(Color.White)
                            .backgroundColor(0xFF315746)
                            .borderRadius(14)
                            .margin(top: 20)
                            .onClick({ _ => this.doChangePassword() })

                        Text("取消")
                            .fontSize(14)
                            .fontColor(0xFF657369)
                            .margin(top: 12, bottom: 4)
                            .onClick({ _ => this.closePasswordChange() })
                    }
                    .padding(20)
                    .width(90.percent)
                    .backgroundColor(Color.White)
                    .borderRadius(20)
                    .margin(bottom: 16)
                }

                Button("退出登录")
                    .backgroundColor(0xFF315746)
                    .fontColor(Color.White)
                    .borderRadius(14)
                    .margin(left: 16, right: 16)
                    .width(100.percent)
                    .onClick({ _ => this.doLogout() })

                Row {
                    Text("书架")
                        .fontSize(16)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0xFF283A30)
                }
                .width(100.percent)
                .padding(left: 16, right: 16, top: 16, bottom: 8)

                if (this.shelfNovels.size == 0) {
                    Column {
                        Text("书架为空")
                            .fontSize(13)
                            .fontColor(0xFF89938A)
                            .margin(top: 20)
                    }
                    .width(100.percent)
                    .alignItems(HorizontalAlign.Center)
                } else {
                    Scroll {
                        Column {
                            ForEach(this.shelfNovels, itemGeneratorFunc: { item: Novel, _: Int64 =>
                                Row {
                                    Column {
                                        Text(item.title)
                                            .fontSize(14)
                                            .fontWeight(FontWeight.Bold)
                                            .fontColor(Color.White)
                                            .maxLines(1)
                                    }
                                    .width(70)
                                    .height(56)
                                    .justifyContent(FlexAlign.Center)
                                    .alignItems(HorizontalAlign.Center)
                                    .backgroundColor(Color(FormatUtil.hexToArgb(item.coverEnd)))
                                    .borderRadius(6)

                                    Column {
                                        Text(item.title)
                                            .fontSize(14)
                                            .fontWeight(FontWeight.Bold)
                                            .fontColor(0xFF283A30)
                                            .maxLines(1)
                                        Text("${item.author} · ${FormatUtil.formatWordCount(item.wordCount)}")
                                            .fontSize(11)
                                            .fontColor(0xFF89938A)
                                            .margin(top: 4)
                                    }
                                    .alignItems(HorizontalAlign.Start)
                                    .layoutWeight(1)
                                    .margin(left: 10)
                                }
                                .width(100.percent)
                                .padding(10)
                                .backgroundColor(Color.White)
                                .borderRadius(12)
                                .margin(bottom: 10)
                                .onClick({ _ => this.openDetail(item) })
                            }, keyGeneratorFunc: { item: Novel, _: Int64 => "${item.id}" })
                        }
                        .padding(left: 16, right: 16)
                    }
                    .width(100.percent)
                    .height(200)
                    .scrollBar(BarState.Off)
                }

                Row {
                    Text("最近浏览")
                        .fontSize(16)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(0xFF283A30)
                }
                .width(100.percent)
                .padding(left: 16, right: 16, top: 16, bottom: 8)

                if (this.recentNovels.size == 0) {
                    Column {
                        Text("暂无浏览记录")
                            .fontSize(13)
                            .fontColor(0xFF89938A)
                            .margin(top: 20)
                    }
                    .width(100.percent)
                    .alignItems(HorizontalAlign.Center)
                } else {
                    Scroll {
                        Column {
                            ForEach(this.recentNovels, itemGeneratorFunc: { item: Novel, _: Int64 =>
                                Row {
                                    Column {
                                        Text(item.title)
                                            .fontSize(14)
                                            .fontWeight(FontWeight.Bold)
                                            .fontColor(Color.White)
                                            .maxLines(1)
                                    }
                                    .width(70)
                                    .height(56)
                                    .justifyContent(FlexAlign.Center)
                                    .alignItems(HorizontalAlign.Center)
                                    .backgroundColor(Color(FormatUtil.hexToArgb(item.coverEnd)))
                                    .borderRadius(6)

                                    Column {
                                        Text(item.title)
                                            .fontSize(14)
                                            .fontWeight(FontWeight.Bold)
                                            .fontColor(0xFF283A30)
                                            .maxLines(1)
                                        Text("${item.author} · ${FormatUtil.formatWordCount(item.wordCount)}")
                                            .fontSize(11)
                                            .fontColor(0xFF89938A)
                                            .margin(top: 4)
                                    }
                                    .alignItems(HorizontalAlign.Start)
                                    .layoutWeight(1)
                                    .margin(left: 10)
                                }
                                .width(100.percent)
                                .padding(10)
                                .backgroundColor(Color.White)
                                .borderRadius(12)
                                .margin(bottom: 10)
                                .onClick({ _ => this.openDetail(item) })
                            }, keyGeneratorFunc: { item: Novel, _: Int64 => "${item.id}" })
                        }
                        .padding(left: 16, right: 16)
                    }
                    .width(100.percent)
                    .layoutWeight(1)
                    .scrollBar(BarState.Off)
                }
            }
        }
        .width(100.percent)
        .height(100.percent)
        .backgroundColor(0xFFF8F6F0)
    }
}