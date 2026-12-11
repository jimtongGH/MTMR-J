// 进程相关：起脱离父进程的子进程、判断进程活着、文件锁
import Foundation

func alive(_ pid: Int32?) -> Bool { guard let pid, pid > 0 else { return false }; return kill(pid, 0) == 0 }

/// 起进程（脱离父进程，父进程退出也不受影响）。注意：子进程继承调用者的"责任进程"，
/// 由 MTMR 调用的 tbcore 拉起的进程，控制别的 App 时用的是 MTMR 的授权
@discardableResult
func spawnDetached(_ path: String, _ args: [String]) -> Int32 {
    var pid: pid_t = 0
    var attr: posix_spawnattr_t?
    posix_spawnattr_init(&attr)
    posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))
    var fa: posix_spawn_file_actions_t?
    posix_spawn_file_actions_init(&fa)
    for fd: Int32 in [0, 1, 2] { posix_spawn_file_actions_addopen(&fa, fd, "/dev/null", fd == 0 ? O_RDONLY : O_WRONLY, 0) }
    let argv: [UnsafeMutablePointer<CChar>?] = ([path] + args).map { strdup($0) } + [nil]
    defer { argv.forEach { free($0) }; posix_spawnattr_destroy(&attr); posix_spawn_file_actions_destroy(&fa) }
    return posix_spawn(&pid, path, &fa, &attr, argv, environ) == 0 ? pid : 0
}

/// 文件锁（flock）。文件描述符都带 O_CLOEXEC，不会漏给子进程
enum FileLock {
    private static func open(_ path: String) -> Int32 { Foundation.open(path, O_RDONLY | O_CREAT | O_CLOEXEC, 0o644) }

    /// 独占地执行 body（等别人放锁）：几个进程同时读-改-写同一个文件时用
    static func exclusive<T>(_ path: String, _ body: () -> T) -> T {
        let fd = open(path)
        if fd >= 0 { flock(fd, LOCK_EX) }
        defer { if fd >= 0 { flock(fd, LOCK_UN); close(fd) } }
        return body()
    }
    /// 拿住锁不放（单实例常驻程序用）；拿不到返回 nil。返回的描述符要一直留着，进程退出时自动释放
    static func hold(_ path: String) -> Int32? {
        let fd = open(path)
        guard fd >= 0 else { return nil }
        if flock(fd, LOCK_EX | LOCK_NB) == 0 { return fd }
        close(fd); return nil
    }
    /// 有没有别的进程拿着这把锁（不拿锁，只看）
    static func isHeld(_ path: String) -> Bool {
        guard let fd = hold(path) else { return true }
        flock(fd, LOCK_UN); close(fd); return false
    }
}
