// 预编译的 AppleScript：编译一次，反复执行或调用里面的处理器（带参数）。
// 不要每次现编译（几千字的脚本一次几百毫秒）；脚本主体要放进处理器里，否则顶层变量会留到下一次
import Foundation
import Carbon.OpenScripting

final class Script {
    let name: String
    private let script: NSAppleScript

    init?(name: String, source: String, log: Log? = nil) {
        self.name = name
        var err: NSDictionary?
        guard let s = NSAppleScript(source: source), s.compileAndReturnError(&err) else {
            log?("脚本 \(name) 编译失败 \(Script.describe(err))"); return nil
        }
        script = s
    }
    convenience init?(file: String, log: Log? = nil) {
        guard let src = try? String(contentsOfFile: file, encoding: .utf8) else { log?("读不到 " + file); return nil }
        self.init(name: (file as NSString).lastPathComponent, source: src, log: log)
    }

    /// 执行整个脚本
    func run() -> Result<String, ScriptError> { finish(script.executeAndReturnError) }

    /// 调用脚本里的处理器：call("seek", ["tab 1 of window id 3", "12.5"])
    func call(_ handler: String, _ args: [String]) -> Result<String, ScriptError> {
        let ev = NSAppleEventDescriptor(eventClass: AEEventClass(kASAppleScriptSuite), eventID: AEEventID(kASSubroutineEvent),
                                        targetDescriptor: nil, returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        ev.setParam(NSAppleEventDescriptor(string: handler.lowercased()), forKeyword: AEKeyword(keyASSubroutineName))
        let list = NSAppleEventDescriptor.list()
        for (i, a) in args.enumerated() { list.insert(NSAppleEventDescriptor(string: a), at: i + 1) }
        ev.setParam(list, forKeyword: keyDirectObject)
        return finish { script.executeAppleEvent(ev, error: $0) }
    }

    private func finish(_ body: (AutoreleasingUnsafeMutablePointer<NSDictionary?>) -> NSAppleEventDescriptor) -> Result<String, ScriptError> {
        var err: NSDictionary?
        let r = body(&err)
        if let err { return .failure(ScriptError(code: err[NSAppleScript.errorNumber] as? Int ?? 0, text: Script.describe(err))) }
        return .success(r.stringValue ?? "")
    }
    static func describe(_ e: NSDictionary?) -> String {
        "\(e?[NSAppleScript.errorNumber] ?? "") \(e?[NSAppleScript.errorMessage] ?? "")"
    }
}

struct ScriptError: Error { let code: Int; let text: String }
