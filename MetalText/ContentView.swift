import Observation
import SwiftUI

struct ContentView: View {
    @State private var demoController = DemoController()
    @State private var fontSize: Double = 15
    @State private var terminalColumns: Int = 0
    @State private var terminalRows: Int = 0

    let monospacedFonts = [
        "Hack",
        "SF Mono",
        "Menlo",
        "Monaco",
        "Courier",
        "Courier New",
        "Consolas",
        "Source Code Pro",
        "Fira Code",
        "JetBrains Mono",
        "Andale Mono"
    ].sorted()

    @State private var selectedFont: String = "Menlo"

    var body: some View {
        TerminalRenderView(
            terminal: demoController.terminal,
            fontSize: fontSize,
            fontName: selectedFont
        ) { columns, rows in
            terminalColumns = columns
            terminalRows = rows
        }
        .onAppear {
            demoController.showInitialText()
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Stress Test") {
                    demoController.toggleStressTest()
                }
            }

            ToolbarItem(placement: .primaryAction) {
                Button("Command Test") {
                    demoController.toggleCommandStressTest()
                }
            }

            ToolbarItem(placement: .primaryAction) {
                HStack {
                    Text("Font Size:")
                    Slider(value: $fontSize, in: 8...30, step: 1)
                        .frame(width: 150)
                    Text("\(Int(fontSize))pt")
                        .frame(width: 40)
                }
            }

            ToolbarItem(placement: .primaryAction) {
                HStack {
                    Text("Font:")
                    Picker("Font", selection: $selectedFont) {
                        ForEach(monospacedFonts.filter { fontExists($0) }, id: \.self) { font in
                            Text(font).tag(font)
                        }
                    }
                    .pickerStyle(MenuPickerStyle())
                    .frame(width: 150)
                }
            }

            ToolbarItem(placement: .primaryAction) {
                HStack {
                    Text("Size:")
                    Text("\(terminalColumns)×\(terminalRows)")
                        .monospacedDigit()
                        .frame(minWidth: 80)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    func fontExists(_ fontName: String) -> Bool {
        NSFont(name: fontName, size: 12) != nil
    }
}

@Observable
class DemoController {
    var terminal: Terminal

    private var isStressTestRunning = false
    private var isCommandStressTestRunning = false
    private var commandProcess: Process?
    private var stressTestTimer: Timer?

    init() {
        terminal = Terminal(width: 80, height: 40)
    }

    func showInitialText() {
        terminal.clear()
        terminal.writeText("Hello World 🌍", x: 0, y: 0)
        terminal.writeText("Terminal Test ⚡️💻", x: 0, y: 1, foregroundColor: SIMD4<Float>(0, 1, 0, 1))
        terminal.writeText("Color Test 🎨🌈", x: 0, y: 2, foregroundColor: SIMD4<Float>(1, 0, 0, 1), backgroundColor: SIMD4<Float>(0, 0, 1, 1))
        terminal.writeText("🚀 Emoji Support! 🎉✨", x: 0, y: 3, foregroundColor: SIMD4<Float>(1, 0.5, 0, 1))
    }

    func toggleStressTest() {
        isStressTestRunning.toggle()

        if isStressTestRunning {
            startStressTest()
        } else {
            stopStressTest()
            showInitialText()
        }
    }

    func toggleCommandStressTest() {
        isCommandStressTestRunning.toggle()

        if isCommandStressTestRunning {
            startCommandStressTest()
        } else {
            stopCommandStressTest()
            showInitialText()
        }
    }

    private func startStressTest() {
        stressTestTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { _ in
            self.updateStressTest()
        }
    }

    private func stopStressTest() {
        stressTestTimer?.invalidate()
        stressTestTimer = nil
    }

    private func updateStressTest() {
        let chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789!@#$%^&*()[]{}.,;:"
        let emojis = "🌍⚡💻🎨🌈🚀🎉✨😀🔥💡🎮🌟💎🏆🎯🎪🎭🎸🎺🌺🌸🍕🍔🍟🍿🎂🍰☕🍺⚽🏀🏈⚾🎾🏐🏓🏸"

        for y in 0..<terminal.height {
            for x in 0..<terminal.width {
                let useEmoji = Float.random(in: 0...1) > 0.5
                let randomChar: Character
                if useEmoji {
                    randomChar = emojis.randomElement() ?? "🌟"
                } else {
                    randomChar = chars.randomElement() ?? "A"
                }

                let fg = SIMD4<Float>(Float.random(in: 0.3...1.0), Float.random(in: 0.3...1.0), Float.random(in: 0.3...1.0), 1.0)
                let bg = SIMD4<Float>(Float.random(in: 0.0...0.2), Float.random(in: 0.0...0.2), Float.random(in: 0.0...0.2), 1.0)

                terminal.setCharacter(x: x, y: y, character: randomChar)
                terminal.setForegroundColor(x: x, y: y, color: fg)
                terminal.setBackgroundColor(x: x, y: y, color: bg)
            }
        }
    }

    private func startCommandStressTest() {
        terminal.clear()
        terminal.addLine("Running: ls -laR ~", foregroundColor: SIMD4<Float>(0, 1, 1, 1))

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/ls")
        process.arguments = ["-laR", NSHomeDirectory()]

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        commandProcess = process

        pipe.fileHandleForReading.readabilityHandler = { [weak self] fileHandle in
            let data = fileHandle.availableData
            if !data.isEmpty {
                let output = String(data: data, encoding: .utf8) ?? ""
                DispatchQueue.main.async {
                    self?.processCommandOutput(output)
                }
            }
        }

        process.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                self?.terminal.addLine("Command completed.", foregroundColor: SIMD4<Float>(0, 1, 0, 1))
                self?.commandProcess = nil
            }
        }

        do {
            try process.run()
        } catch {
            terminal.addLine("Error: \(error)", foregroundColor: SIMD4<Float>(1, 0, 0, 1))
            isCommandStressTestRunning = false
        }
    }

    private func stopCommandStressTest() {
        commandProcess?.terminate()
        commandProcess = nil
    }

    private func processCommandOutput(_ output: String) {
        let lines = output.components(separatedBy: .newlines)
        for line in lines where !line.isEmpty {
            terminal.addLine(line)
        }
    }
}
