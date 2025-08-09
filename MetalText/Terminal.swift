import Foundation
import simd

class Terminal {
    struct Cell {
        var character: Character = " "
        var foregroundColor = SIMD4<Float>(1, 1, 1, 1)
        var backgroundColor = SIMD4<Float>(0, 0, 0, 1)
    }

    private(set) var width: Int
    private(set) var height: Int
    private var cells: [[Cell]]
    private(set) var cursorX: Int = 0
    private(set) var cursorY: Int = 0

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        self.cells = Array(repeating: Array(repeating: Cell(), count: width), count: height)
    }

    func resize(width: Int, height: Int) {
        let newCells = Array(repeating: Array(repeating: Cell(), count: width), count: height)

        var mutableCells = newCells
        for y in 0..<min(height, self.height) {
            for x in 0..<min(width, self.width) {
                mutableCells[y][x] = cells[y][x]
            }
        }

        self.width = width
        self.height = height
        self.cells = mutableCells
    }

    func clear() {
        cells = Array(repeating: Array(repeating: Cell(), count: width), count: height)
        cursorX = 0
        cursorY = 0
    }

    func setCharacter(x: Int, y: Int, character: Character) {
        guard x >= 0 && x < width && y >= 0 && y < height else {
            return
        }
        cells[y][x].character = character
    }

    func setForegroundColor(x: Int, y: Int, color: SIMD4<Float>) {
        guard x >= 0 && x < width && y >= 0 && y < height else {
            return
        }
        cells[y][x].foregroundColor = color
    }

    func setBackgroundColor(x: Int, y: Int, color: SIMD4<Float>) {
        guard x >= 0 && x < width && y >= 0 && y < height else {
            return
        }
        cells[y][x].backgroundColor = color
    }

    func writeText(_ text: String, x: Int, y: Int, foregroundColor: SIMD4<Float>? = nil, backgroundColor: SIMD4<Float>? = nil) {
        var currentX = x
        let fg = foregroundColor ?? SIMD4<Float>(1, 1, 1, 1)
        let bg = backgroundColor ?? SIMD4<Float>(0, 0, 0, 1)

        for char in text {
            if char == "\n" {
                return
            }
            if currentX < width {
                cells[y][currentX] = Cell(character: char, foregroundColor: fg, backgroundColor: bg)
                currentX += 1
            } else {
                break
            }
        }
    }

    func getCellsForRendering() -> [(cell: Cell, x: Int, y: Int)] {
        var result: [(Cell, Int, Int)] = []
        for y in 0..<height {
            for x in 0..<width {
                result.append((cells[y][x], x, y))
            }
        }
        return result
    }

    func scrollUp() {
        for y in 0..<(height - 1) {
            cells[y] = cells[y + 1]
        }
        cells[height - 1] = Array(repeating: Cell(), count: width)
    }

    func addLine(_ text: String, foregroundColor: SIMD4<Float>? = nil, backgroundColor: SIMD4<Float>? = nil) {
        let fg = foregroundColor ?? SIMD4<Float>(1, 1, 1, 1)
        let bg = backgroundColor ?? SIMD4<Float>(0, 0, 0, 1)

        if cursorY >= height {
            scrollUp()
            cursorY = height - 1
        }

        for x in 0..<width {
            cells[cursorY][x] = Cell()
        }

        cursorX = 0
        for char in text.prefix(width) {
            cells[cursorY][cursorX] = Cell(character: char, foregroundColor: fg, backgroundColor: bg)
            cursorX += 1
        }

        cursorX = 0
        cursorY += 1
    }
}
