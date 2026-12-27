import Foundation

/// Bốn dạng của mỗi linh thú. Nhìn ngang, mặt quay sang phải. B thân, D sẫm, L bụng, G vàng, A giáp, E mắt.
extension Beast {
    func rows(form: Int) -> [String] {
        switch (self, form) {
        case (.phoenix, 0): [
            "........G.......",
            ".......BBB......",
            "......BBBBB.....",
            ".....BBBBEB.....",
            ".....BBBBBBG....",
            "..G.BBBBBBB.....",
            "...DBBBBLLB.....",
            "....BBBLLLL.....",
            ".....LLLL.......",
        ]
        case (.phoenix, 2): [
            "..........G.G...",
            "..........AAG...",
            ".........AAEBG..",
            "G..G.....ABBB...",
            "DG.DG...ABBB....",
            "BDGBDAAABBBB....",
            ".BDGAABBABBL....",
            "GDBBBABBAAL.....",
            "DG...LAAL.......",
        ]
        case (.phoenix, 3): [
            ".........G.G.G..",
            "G.........GGG...",
            "DG.G......AAG...",
            "BDGDG....GAEBG..",
            ".BDBDG...ABBB...",
            "GDBDBD..GABB....",
            "DGBDBAAAGBBB....",
            "G.BDAAGAABBL....",
            ".GDBBAAGAAL.....",
            "DG...GAAG.......",
        ]
        case (.phoenix, _): [
            "...........GG...",
            "..........GBB...",
            ".........BBEBG..",
            "G........BBBB...",
            "DG......BBBB....",
            "BDG..BBBBBBB....",
            ".BDGBBBBBBL.....",
            "GDBBBBBBBL......",
            "DG...LLLL.......",
        ]
        case (.dragon, 0): [
            ".........G..G...",
            "........BBBBBB..",
            ".......BBBBEBB..",
            ".......BBBBEBBB.",
            "G......BBBBBBBB.",
            "DB.....BBBBLLL..",
            ".BBBBBBBBBB.....",
            "..BBBBBBBBL.....",
            "..LLLLLLLL......",
        ]
        case (.dragon, 2): [
            "..........G..G..",
            "..........GAAG..",
            ".........GAAEBB.",
            "G........GABBBBB",
            "DG..A.A.GABBLLG.",
            ".BD.AGAGAABL....",
            ".BBDAABAABBL....",
            "..BBBAABAAB.....",
            "...LLAALLL......",
        ]
        case (.dragon, 3): [
            "........G.G..G..",
            ".........GGAAGG.",
            "........GGAAEBB.",
            "G.......GGABBBBB",
            "GG.....GGABBLLGG",
            "DBG.G.G.GABBG...",
            "GBBDAGAGAABG....",
            ".GBBAAGAAGBL....",
            "..BBGAAGAAB.....",
            "...GGAAGGL......",
        ]
        case (.dragon, _): [
            "...........G.G..",
            "..........BBBB..",
            ".........GBBEBB.",
            "G........GBBBBBB",
            "DG......GBBBLLG.",
            ".BD..G.G.BBL....",
            ".BBDBBBBBBBL....",
            "..BBBBBBBBB.....",
            "...LLLLLLL......",
        ]
        case (.qilin, 0): [
            "...........G....",
            "........DDBBBB..",
            ".......DDBBBEBB.",
            ".......DDBBBEBB.",
            "G......DDBBBBLL.",
            "DG.....DDBBBBL..",
            ".DBBBBBBDDBB....",
            "..BBBBBBBBB.....",
            "...LLLLLLL......",
        ]
        case (.qilin, 2): [
            ".............GG.",
            "............GG..",
            ".........DDAAA..",
            "G.......DDAAEBB.",
            "DG......DDABBBLL",
            ".DG.....DDAABB..",
            "..DAAGAAADDB....",
            "..BAAGAABBD.....",
            "..BBAAABBBB.....",
            "...LLLLLLL......",
        ]
        case (.qilin, 3): [
            "..........G...GG",
            "...........G.GG.",
            "........GGDGGA..",
            "G......GDDAAEBB.",
            "GG.....GDDABBBLL",
            "DGG....GDDAABBG.",
            ".DGGAGAGADDGG...",
            "..GAAGAAGAAG....",
            "..BBAAGAABAB....",
            "..BAAGAAABB.....",
            "...GGAAAGG......",
        ]
        case (.qilin, _): [
            ".............G..",
            "............G...",
            ".........DDBBB..",
            "G.......DDBBEBB.",
            "DG......DDBBBBLL",
            ".DG.....DDDBBB..",
            "..DBBBBBBDDB....",
            "..BBBBBBBBD.....",
            "..BBBBBBBBB.....",
            "...LLLLLLL......",
        ]
        case (.turtle, 0): [
            "....DDDDD.......",
            "..DDBBGBBDD.LLL.",
            "..DBGBBBGBDLLLEL",
            ".DBBBBGBBBDLLLEL",
            ".DDDDDDDDDDLLLLL",
            "..LLLLLLLLL.LLL.",
        ]
        case (.turtle, 2): [
            "....G..G..G.....",
            "....AAAAAA......",
            "..AADDGDDGAA....",
            ".ABBGBBGBBGBALL.",
            ".AGBBGBBGBBALLEL",
            "ABBGBBGBBGBALLLL",
            "AAAAAAAAAAAALLL.",
            "L.LLLLLLLLLL....",
        ]
        // Huyền Vũ: rùa và rắn.
        case (.turtle, 3): [
            ".....GG.........",
            "....LLEL........",
            "....LL..........",
            "...G.LL.G..G....",
            "....AGLLGA......",
            "..AAGBLGBGAA.GG.",
            ".ABBGBBGBBGBALL.",
            ".AGBBGBBGBBALLEL",
            "GBBGBBGBBGBALLLL",
            "GAAGAAGAAGAALLLG",
            "L.GLLGLLGLLG....",
        ]
        case (.turtle, _): [
            "....DDDDDD......",
            "..DDBBGBBGDD....",
            ".DBBGBBGBBGBDLL.",
            ".DGBBGBBGBBDLLEL",
            "DBBGBBGBBGBBDLLL",
            "DDDDDDDDDDDDLLL.",
            "L.LLLLLLLLLL....",
        ]
        }
    }

    /// Hình đang mặc: tháng 12 thì đội mũ.
    func dressedRows(form: Int) -> [String] { Season.isOn ? hatted(rows(form: form)) : rows(form: form) }

    /// Mũ len đỏ viền trắng đội ngay trên mắt, chóp mũ rủ về phía sau.
    func hatted(_ rows: [String]) -> [String] {
        // Huyền Vũ có hai đầu: lấy con mắt ngoài cùng bên phải, tức là đầu rùa.
        let eyes = rows.enumerated().flatMap { y, row in row.enumerated().filter { $0.element == "E" }.map { (x: $0.offset, y: y) } }
        guard let eye = eyes.min(by: { ($1.x, $0.y) < ($0.x, $1.y) }) else { return rows }
        let pad = max(0, 3 - eye.y), brim = eye.y + pad - 1
        var cells = (Array(repeating: String(repeating: ".", count: Self.width), count: pad) + rows).map(Array.init)
        for x in eye.x - 2...eye.x + 1 { cells[brim][x] = "W" }
        for x in eye.x - 2...eye.x { cells[brim - 1][x] = "R" }
        for x in eye.x - 2...eye.x - 1 { cells[brim - 2][x] = "R" }
        cells[brim - 2][eye.x - 3] = "W"
        return cells.map { String($0) }
    }

    func hasWings(form: Int) -> Bool { self == .phoenix || (self == .dragon && form == 3) }
}
