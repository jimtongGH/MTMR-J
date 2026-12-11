// 小文件存取：JSON、单个值、开关（文件在 = 开）、日志。
// 契约：写入一律原子替换（读的一方永远读到完整内容）；读坏了不硬撑——把坏文件挪到 *.corrupt-时间 留证，
//   返回 nil 让调用方用默认值，绝不让坏文件被默认值悄悄覆盖掉（数据丢了也能找回来）
import Foundation

/// 读进来的数据自己检查一遍：字段越界就修正，修不了返回 nil（这一条丢掉，其余照用）
protocol Validated { func validated() -> Self? }

enum Store {
    static var log = Log.named("store")          // 测试时换成临时文件

    /// 读 JSON。文件不在返回 nil；解析失败先隔离坏文件、记日志，再返回 nil
    static func readJSON<T: Decodable>(_ path: String, as: T.Type) -> T? {
        guard let d = FileManager.default.contents(atPath: path) else { return nil }
        do { return try JSONDecoder().decode(T.self, from: d) }
        catch { quarantine(path, "\(error)"); return nil }
    }
    /// 读一组：整份坏了同上；单条坏了（缺字段、类型不对、校验不过）只丢那一条
    static func readList<T: Decodable & Validated>(_ path: String, of: T.Type) -> [T]? {
        guard let items = readJSON(path, as: [Lossy<T>].self) else { return nil }
        let good = items.compactMap { $0.value?.validated() }
        if good.count != items.count { log("\((path as NSString).lastPathComponent)：丢掉 \(items.count - good.count) 条坏数据") }
        return good
    }
    static func writeJSON<T: Encodable>(_ path: String, _ v: T, pretty: Bool = false) {
        let enc = JSONEncoder()
        if pretty { enc.outputFormatting = [.prettyPrinted] }
        do { try enc.encode(v).write(to: URL(fileURLWithPath: path), options: .atomic) }
        catch { log("写 \((path as NSString).lastPathComponent) 失败：\(error.localizedDescription)") }
    }
    static func readText(_ path: String) -> String? {
        (try? String(contentsOfFile: path, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    static func writeText(_ path: String, _ s: String) { try? s.write(toFile: path, atomically: true, encoding: .utf8) }

    /// 文件修改时间距今多少秒；文件不在返回 nil
    static func age(_ path: String) -> TimeInterval? {
        ((try? FileManager.default.attributesOfItem(atPath: path))?[.modificationDate] as? Date).map { Date().timeIntervalSince($0) }
    }

    private static func quarantine(_ path: String, _ why: String) {
        let to = path + ".corrupt-" + String(Int(Date().timeIntervalSince1970))
        try? FileManager.default.moveItem(atPath: path, toPath: to)
        log("\((path as NSString).lastPathComponent) 解析失败，已挪到 \((to as NSString).lastPathComponent)：\(why.prefix(200))")
    }
}

/// 逐条解码：这一条坏了是 nil，不连累整个数组
struct Lossy<T: Decodable>: Decodable {
    let value: T?
    init(from d: Decoder) throws { value = try? T(from: d) }
}

/// 一个记在文件里的开关：文件在 = 开。各个"记住上次的选择"都用它
struct Flag {
    let path: String
    init(_ name: String) { path = DIR + "/" + name }
    init(path: String) { self.path = path }
    var isOn: Bool {
        get { FileManager.default.fileExists(atPath: path) }
        nonmutating set {
            guard newValue != isOn else { return }       // 幂等：已经是这个状态就不动
            if newValue { FileManager.default.createFile(atPath: path, contents: nil) }
            else { try? FileManager.default.removeItem(atPath: path) }
        }
    }
    func toggle() { isOn.toggle() }
}

/// 轻量结构化日志：一行一条「时间 [模块] 内容」，只记状态切换、出错和降级。
/// 多个进程可以同时写（O_APPEND 一次写一整行）；超过 128 KB 时保留后一半
struct Log {
    let path: String, tag: String
    init(_ name: String, tag: String) { path = DIR + "/" + name; self.tag = tag }
    init(path: String, tag: String) { self.path = path; self.tag = tag }
    /// 所有模块共用一个日志文件 .touchbar.log，按 [模块] 区分，出问题时一个地方就能看到前因后果
    static func named(_ tag: String) -> Log { Log(".touchbar.log", tag: tag) }
    private static let fmt: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "MM-dd HH:mm:ss"; return f
    }()
    func callAsFunction(_ msg: String) {
        let line = "\(Log.fmt.string(from: Date())) [\(tag)] \(msg)\n"
        let fd = open(path, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0o644)
        guard fd >= 0 else { return }
        line.withCString { _ = write(fd, $0, strlen($0)) }
        let size = lseek(fd, 0, SEEK_END)
        close(fd)
        if size > 131_072, let d = FileManager.default.contents(atPath: path) {     // 有界：砍掉前一半
            let tail = d.suffix(from: d.count / 2)
            let cut = tail.firstIndex(of: 0x0A).map { tail.index(after: $0) } ?? tail.startIndex
            try? Data(tail[cut...]).write(to: URL(fileURLWithPath: path), options: .atomic)
        }
    }
    /// 最近几行（诊断用）
    func tail(_ n: Int) -> [String] {
        guard let s = try? String(contentsOfFile: path, encoding: .utf8) else { return [] }
        return Array(s.split(separator: "\n").suffix(n).map(String.init))
    }
}
