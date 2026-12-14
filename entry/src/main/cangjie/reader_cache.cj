package ohos_app_cangjie_entry

import kit.PerformanceAnalysisKit.*

import std.fs.*
import std.collection.*
import std.sync.*

class ReaderCacheEntry {
    let key: String
    let body: String

    init(key: String, body: String) {
        this.key = key
        this.body = body
    }
}

class ReaderDiskCache {

    static var baseDir: String = ""

    static let chapterCapacity: Int64 = 20
    static let metadataCapacity: Int64 = 8
    static let maxEntryBytes: Int64 = 262144

    private static let mutex = Mutex()
    private static var prefetchBusy: Bool = false

    private static func cachePath(metadata: Bool): String {
        if (metadata) {
            return baseDir + "/reader_metadata_cache.json"
        }

        return baseDir + "/reader_chapter_cache.json"
    }

    // 从磁盘恢复缓存及 LRU 顺序
    private static func readEntries(
        metadata: Bool
    ): ArrayList<ReaderCacheEntry> {

        let entries = ArrayList<ReaderCacheEntry>()

        try {
            if (baseDir.size == 0) {
                return entries
            }

            Hilog.info(0, "ReaderCache", "Reading: " + cachePath(metadata))
            let path = Path(cachePath(metadata))

            if (!exists(path)) {
                return entries
            }

            let root = parseJson(
                File.readFrom(path)
            ).asArray()

            for (i in 0..root.size()) {
                let obj = root.at(i).asObject()

                let key = obj.get("key")
                    .getOrThrow().asString()

                let body = obj.get("body")
                    .getOrThrow().asString()

                entries.add(
                    ReaderCacheEntry(key, body)
                )
            }

        } catch (e: Exception) {
            Hilog.info(0, "ReaderCache", "Disk read failed: " + e.message)
            return ArrayList<ReaderCacheEntry>()
        }

        return entries
    }

    // 将缓存及访问顺序写入磁盘
    private static func writeEntries(
        entries: ArrayList<ReaderCacheEntry>,
        metadata: Bool
    ): Unit {

        if (baseDir.size == 0) { return }

        try {
            let root = JsonNode.newArray()

            for (entry in entries) {
                let obj = JsonNode.newObject()

                obj.put(
                    "key",
                    JsonNode.newString(entry.key)
                )

                obj.put(
                    "body",
                    JsonNode.newString(entry.body)
                )

                root.add(obj)
            }

            let target = cachePath(metadata)
            Hilog.info(0, "ReaderCache", "Writing: " + target)
            let temp = target + ".tmp"

            File.writeTo(
                Path(temp),
                root.toText().toArray()
            )

            rename(
                Path(temp),
                to: Path(target),
                overwrite: true
            )

        } catch (e: Exception) {
            Hilog.info(0, "ReaderCache", "Disk write failed: " + e.message)
        }
    }

    // 查询缓存

    public static func invalidateNovel(novelId: Int64): Unit {
        let prefix = "/api/novels/${novelId}/"

        synchronized(mutex) {
            for (metadata in [true, false]) {
                let entries = readEntries(metadata)
                let retained = ArrayList<ReaderCacheEntry>()

                for (entry in entries) {
                    if (entry.key != "/api/novels" &&
                        !entry.key.startsWith(prefix)) {
                        retained.add(entry)
                    }
                }

                writeEntries(retained, metadata)
            }
        }
    }

    public static func get(
        key: String,
        metadata: Bool,
        touch: Bool
    ): String {

        synchronized(mutex) {
            let entries = readEntries(metadata)

            for (i in 0..entries.size) {
                if (entries[i].key == key) {

                    let entry = entries[i]

                    // 命中后移动到队尾
                    if (touch) {
                        entries.remove(i..(i + 1))
                        entries.add(entry)
                        writeEntries(entries, metadata)
                    }

                    return entry.body
                }
            }
        }

        return ""
    }

    // 插入缓存及 LRU 淘汰
    public static func put(
        key: String,
        body: String,
        metadata: Bool
    ): Unit {

        if (baseDir.size == 0 ||
            body.size == 0 ||
            body.size > maxEntryBytes) {
            return
        }

        synchronized(mutex) {
            let entries = readEntries(metadata)

            // 已存在则先删除旧记录
            for (i in 0..entries.size) {
                if (entries[i].key == key) {
                    entries.remove(i..(i + 1))
                    break
                }
            }

            // 新记录放到队尾
            entries.add(
                ReaderCacheEntry(key, body)
            )

            let capacity = if (metadata) {
                metadataCapacity
            } else {
                chapterCapacity
            }

            // 超出容量，淘汰队首记录
            while (entries.size > capacity) {

                Hilog.info(0, "ReaderCache", "[ReaderCache] EVICT " +
                    entries[0].key
                )

                entries.remove(0..1)
            }

            writeEntries(entries, metadata)

            Hilog.info(0, "ReaderCache", "[ReaderCache] PUT " + key)
        }
    }

    // 限制同时只执行一个预加载任务
    public static func tryStartPrefetch(): Bool {
        synchronized(mutex) {
            if (prefetchBusy) {
                return false
            }

            prefetchBusy = true
            return true
        }
    }

    public static func finishPrefetch(): Unit {
        synchronized(mutex) {
            prefetchBusy = false
        }
    }
}

class ReaderLocalProgress {

    private static let mutex = Mutex()

    private static func progressPath(
        userId: Int64,
        novelId: Int64
    ): String {
        return ReaderDiskCache.baseDir +
            "/device_progress_${novelId}.json"
    }

    public static func load(
        userId: Int64,
        novelId: Int64
    ): (Int64, Float64, Bool) {

        synchronized(mutex) {
            try {
                if (userId <= 0 ||
                    ReaderDiskCache.baseDir.size == 0) {
                    return (0, 0.0, false)
                }

                let path = Path(
                    progressPath(userId, novelId)
                )

                if (!exists(path)) {
                    return (0, 0.0, false)
                }

                let root = parseJson(
                    File.readFrom(path)
                ).asObject()

                let chapter = jsonOptInt(
                    root, "chapterNo", 0
                )

                let ratio = jsonOptFloat(
                    root, "scrollRatio", 0.0
                )

                let pending = jsonOptBool(
                    root, "pending", false
                )

                if (chapter <= 0 ||
                    ratio < 0.0 || ratio > 1.0) {
                    return (0, 0.0, false)
                }

                return (chapter, ratio, pending)

            } catch (e: Exception) {
                Hilog.info(0, "ReaderCache",
                    "PROGRESS DISK READ ERROR: " + e.message)
                return (0, 0.0, false)
            }
        }
    }

    public static func save(
        userId: Int64,
        novelId: Int64,
        chapterNo: Int64,
        ratio: Float64,
        pending: Bool
    ): Bool {

        synchronized(mutex) {
            try {
                if (userId <= 0 ||
                    ReaderDiskCache.baseDir.size == 0) {
                    return false
                }

                let root = JsonNode.newObject()

                root.put(
                    "chapterNo",
                    JsonNode.newInt(chapterNo)
                )

                root.put(
                    "scrollRatio",
                    JsonNode.newFloat(ratio)
                )

                root.put(
                    "pending",
                    JsonNode.newBool(pending)
                )

                Hilog.info(0, "ReaderCache", "PROGRESS WRITING LOCAL FILE")
                let target = progressPath(
                    userId, novelId
                )

                let temp = target + ".tmp"

                File.writeTo(
                    Path(temp),
                    root.toText().toArray()
                )

                rename(
                    Path(temp),
                    to: Path(target),
                    overwrite: true
                )

                return true

            } catch (e: Exception) {
                Hilog.info(0, "ReaderCache",
                    "PROGRESS DISK WRITE ERROR: " + e.message)
                return false
            }
        }
    }
}
