#!/usr/bin/env swift
import Foundation

// QFPerf.swift
// Runs the app with QFPERF=1, collects os_log stream, parses PERF lines and writes artifacts/perf/latest.json
// Usage: make perf (or run directly)

struct PerfResult: Codable { let coldStartMs: Int; let panelOpenMs: Int; let idleMB: Int; let cmdPaletteOpenMs: Int }

let fileManager = FileManager.default
let artifactsDir = URL(fileURLWithPath: "artifacts/perf").standardized
try? fileManager.createDirectory(at: artifactsDir, withIntermediateDirectories: true)
let outFile = artifactsDir.appendingPathComponent("latest.json")

// Paths
let projectRoot = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let appPath = projectRoot.appendingPathComponent("build/Build/Products/Debug/QuickFolder.app")

func run(_ cmd: String, env: [String:String] = [:], timeout: TimeInterval? = nil) throws -> (Int32, String) {
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: "/bin/zsh")
    var envAll = ProcessInfo.processInfo.environment
    envAll.merge(env) { _, new in new }
    proc.environment = envAll
    proc.arguments = ["-lc", cmd]
    let pipe = Pipe()
    proc.standardOutput = pipe
    proc.standardError = pipe
    try proc.run()
    if let t = timeout {
        DispatchQueue.global().asyncAfter(deadline: .now() + t) { if proc.isRunning { proc.terminate() } }
    }
    let data = try pipe.fileHandleForReading.readToEnd() ?? Data()
    proc.waitUntilExit()
    return (proc.terminationStatus, String(data: data, encoding: .utf8) ?? "")
}

// 1) Build Debug if needed
let (xcStatus, xcOut) = try run("xcodebuild -project QuickFolder.xcodeproj -scheme QuickFolder -configuration Debug -derivedDataPath build -quiet build", timeout: 600)
if xcStatus != 0 { fputs("Build failed\n\n\(xcOut)\n", stderr); exit(1) }

// 2) Start log stream focused on our subsystem/category
let logCmd = "log stream --style compact --level debug --predicate 'subsystem == \"com.grm.quickfolder\" && category == \"perf\"'"
let logProc = Process()
logProc.executableURL = URL(fileURLWithPath: "/bin/zsh")
logProc.arguments = ["-lc", logCmd]
let logPipe = Pipe()
logProc.standardOutput = logPipe
logProc.standardError = logPipe
try logProc.run()

// 3) Launch app with QFPERF=1 and wait for it to emit numbers
let launchCmd = "QFPERF=1 open -n \"\(appPath.path)\""
let (_, _) = try run(launchCmd)

// 4) Parse up to 20 seconds for PERF lines
let deadline = Date().addingTimeInterval(20)
var cold: Int?; var panel: Int?; var idle: Int?; var cmdk: Int?

func parseLine(_ s: String) {
    if let r = s.range(of: "PERF ColdStartMs: ") {
        let n = String(s[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        cold = Int(n)
    }
    if let r = s.range(of: "PERF PanelOpenMs: ") {
        let n = String(s[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        panel = Int(n)
    }
    if let r = s.range(of: "PERF IdleMB: ") {
        let n = String(s[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        idle = Int(n)
    }
    if let r = s.range(of: "PERF CmdPaletteOpenMs: ") {
        let n = String(s[r.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        cmdk = Int(n)
    }
}

let handle = logPipe.fileHandleForReading
while Date() < deadline && (cold == nil || panel == nil || idle == nil || cmdk == nil) {
    if let data = try? handle.read(upToCount: 4096), let s = String(data: data, encoding: .utf8), !s.isEmpty {
        s.split(separator: "\n").forEach { parseLine(String($0)) }
    } else {
        usleep(50_000)
    }
}

logProc.terminate()

if cold == nil || panel == nil || idle == nil || cmdk == nil {
    fputs("Timed out waiting for PERF metrics (got cold=\(String(describing: cold)) panel=\(String(describing: panel)) idle=\(String(describing: idle)) cmdk=\(String(describing: cmdk)))\n", stderr)
    exit(2)
}

let result = PerfResult(coldStartMs: cold!, panelOpenMs: panel!, idleMB: idle!, cmdPaletteOpenMs: cmdk!)
let json = try JSONEncoder().encode(result)
try json.write(to: outFile)
print(String(data: json, encoding: .utf8)!)