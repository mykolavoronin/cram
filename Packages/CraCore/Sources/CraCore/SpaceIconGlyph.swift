import Foundation

/// How a Space's icon is drawn. Arc draws the icons of its picker from Ionicons, a font both apps bundle (MIT,
/// resources/licenses/Ionicons.txt), and SF Symbols have other silhouettes (docs/arc-reverse-engineering.md). A space
/// still stores an SF Symbol's name: a symbol listed here is drawn as its Ionicons glyph, any other as itself.
public enum SpaceIconGlyph {
    /// The Ionicons glyph for a stored symbol: its name in the font and its character.
    public static func ionicon(forSymbol symbol: String) -> (name: String, character: String)? { glyphs[symbol] }

    /// Every stored symbol that is drawn as an Ionicons glyph.
    public static var symbols: [String] { Array(glyphs.keys) }

    /// The icon that says what an emoji says, nil for an emoji with no icon near it (a face, a flag), which stays.
    public static func symbol(forEmoji emoji: String) -> String? { symbolsByEmoji[plain(emoji)] }

    /// With or without the emoji variation selector and a skin tone, it is the same emoji.
    private static func plain(_ emoji: String) -> String {
        var kept = String.UnicodeScalarView()
        kept.append(contentsOf: emoji.unicodeScalars.filter { $0.value != 0xFE0F && !(0x1F3FB...0x1F3FF).contains($0.value) })
        return String(kept)
    }

    private static let glyphs: [String: (name: String, character: String)] = [
        "star.fill": ("star", "\u{f53b}"), "bookmark.fill": ("bookmark", "\u{f193}"),
        "heart.fill": ("heart", "\u{f33d}"), "flag.fill": ("flag", "\u{f2da}"), "bolt.fill": ("flash", "\u{f2e3}"),
        "triangle.fill": ("triangle", "\u{f598}"), "asterisk": ("medical", "\u{f3f7}"),
        "bell.fill": ("notifications", "\u{f42d}"), "lightbulb.fill": ("bulb", "\u{f1a8}"),
        "triangle.circle.fill": ("shapes", "\u{f517}"), "square.grid.2x2.fill": ("grid", "\u{f31c}"),
        "circle.grid.3x3.fill": ("apps", "\u{f121}"), "square.stack.3d.up.fill": ("layers", "\u{f370}"),
        "cylinder.split.1x2.fill": ("server", "\u{f511}"), "rectangle.stack.fill": ("albums", "\u{f10f}"),
        "square.on.square.fill": ("copy", "\u{f26b}"), "folder.fill": ("folder", "\u{f2f2}"),
        "tray.full.fill": ("file-tray-full", "\u{f2c5}"), "calendar": ("calendar", "\u{f1b7}"),
        "envelope.fill": ("mail", "\u{f3e5}"), "checkmark.square.fill": ("checkbox", "\u{f1fc}"),
        "doc.fill": ("document", "\u{f286}"), "book.fill": ("book", "\u{f190}"),
        "ellipsis.bubble.fill": ("chatbubble-ellipses", "\u{f1f3}"), "person.2.fill": ("people", "\u{f451}"),
        "apple.terminal.fill": ("terminal", "\u{f565}"), "wrench.and.screwdriver.fill": ("construct", "\u{f262}"),
        "square.fill": ("square", "\u{f535}"), "oval.portrait.fill": ("egg", "\u{f29b}"),
        "circle.fill": ("ellipse", "\u{f29e}"), "moon.fill": ("moon", "\u{f40f}"),
        "sun.max.fill": ("sunny", "\u{f54d}"), "globe.americas.fill": ("planet", "\u{f472}"),
        "leaf.fill": ("leaf", "\u{f373}"), "cloud.fill": ("cloud", "\u{f23b}"), "pawprint.fill": ("paw", "\u{f448}"),
        "basket.fill": ("basket", "\u{f166}"), "gift.fill": ("gift", "\u{f2fe}"),
        "bed.double.fill": ("bed", "\u{f17b}"), "fork.knife": ("restaurant", "\u{f4e1}"),
        "dumbbell.fill": ("barbell", "\u{f15d}"), "airplane": ("airplane", "\u{f109}"),
        "music.note": ("musical-note", "\u{f415}"), "paintpalette.fill": ("color-palette", "\u{f259}"),
        "video.fill": ("videocam", "\u{f5a4}"), "bandage.fill": ("bandage", "\u{f157}"),
        "chevron.left.forwardslash.chevron.right": ("code", "\u{f24d}"), "baseball.fill": ("baseball", "\u{f163}"),
        "cloud": ("cloud-outline", "\u{f236}"), "map.fill": ("map", "\u{f3f1}"),
        "flame.fill": ("bonfire", "\u{f18d}"), "birthday.cake.fill": ("pizza", "\u{f46f}"),
        "theatermasks.fill": ("skull", "\u{f52c}"), "scroll.fill": ("receipt", "\u{f4ba}"),
        "hand.thumbsup.fill": ("thumbs-up", "\u{f571}"), "tram.fill": ("train", "\u{f586}"),
        "house.fill": ("home", "\u{f349}"), "building.2.fill": ("business", "\u{f1ae}"),
        "briefcase.fill": ("briefcase", "\u{f199}"), "graduationcap.fill": ("school", "\u{f505}"),
        "cart.fill": ("cart", "\u{f1e4}"), "creditcard.fill": ("card", "\u{f1c9}"),
        "lock.fill": ("lock-closed", "\u{f388}"), "key.fill": ("key", "\u{f364}"), "wifi": ("wifi", "\u{f5c5}"),
        "desktopcomputer": ("desktop", "\u{f27a}"), "laptopcomputer": ("laptop", "\u{f36d}"),
        "iphone": ("phone-portrait", "\u{f463}"), "headphones": ("headset", "\u{f32e}"),
        "camera.fill": ("camera", "\u{f1c0}"), "photo.fill": ("image", "\u{f352}"), "mic.fill": ("mic", "\u{f40c}"),
        "speaker.wave.2.fill": ("volume-high", "\u{f5a7}"), "tv.fill": ("tv", "\u{f59e}"),
        "gamecontroller.fill": ("game-controller", "\u{f2fb}"), "car.fill": ("car", "\u{f1c6}"),
        "bicycle": ("bicycle", "\u{f181}"), "bus.fill": ("bus", "\u{f1ab}"), "ferry.fill": ("boat", "\u{f187}"),
        "figure.walk": ("walk", "\u{f5b6}"), "cup.and.saucer.fill": ("cafe", "\u{f1b1}"),
        "drop.fill": ("water", "\u{f5c2}"), "snowflake": ("snow", "\u{f52f}"),
        "umbrella.fill": ("umbrella", "\u{f5a1}"), "location.fill": ("navigate", "\u{f41e}"),
        "tag.fill": ("pricetag", "\u{f499}"), "link": ("link", "\u{f379}"),
        "paperplane.fill": ("paper-plane", "\u{f43c}"), "printer.fill": ("print", "\u{f49f}"),
        "scissors": ("cut", "\u{f277}"), "pencil": ("pencil", "\u{f44b}"),
        "paintbrush.pointed.fill": ("brush", "\u{f19f}"), "trophy.fill": ("trophy", "\u{f59b}"),
        "medal.fill": ("medal", "\u{f3f4}"), "chart.bar.fill": ("bar-chart", "\u{f15a}"),
        "clock.fill": ("time", "\u{f577}"), "hourglass": ("hourglass", "\u{f34c}"),
        "magnifyingglass": ("search", "\u{f50b}"), "newspaper.fill": ("newspaper", "\u{f421}"),
        "hammer.fill": ("hammer", "\u{f31f}"), "cross.case.fill": ("medkit", "\u{f3fa}"),
        "flask.fill": ("flask", "\u{f2e9}"), "globe": ("globe", "\u{f316}"), "location.north.circle.fill": ("compass", "\u{f25f}"),
        "cube.fill": ("cube", "\u{f274}"), "gearshape.fill": ("settings", "\u{f514}"),
        "eyeglasses": ("glasses", "\u{f313}"), "film": ("film", "\u{f2ce}"), "wineglass.fill": ("wine", "\u{f5c8}"),
        "mug.fill": ("beer", "\u{f17e}"), "tshirt.fill": ("shirt", "\u{f526}"),
        "soccerball": ("football", "\u{f2f5}"), "cloud.rain.fill": ("rainy", "\u{f4b4}"),
        "shield.fill": ("shield", "\u{f523}"), "megaphone.fill": ("megaphone", "\u{f3fd}"),
        "banknote.fill": ("cash", "\u{f1e7}"), "ladybug.fill": ("bug", "\u{f1a2}"),
        "camera.macro": ("flower", "\u{f2ec}"),
    ]

    private static let symbolsByEmoji: [String: String] = {
        var all: [String: String] = [:]
        for (symbol, emoji) in emojiBySymbol {
            for e in emoji.split(separator: " ") { all[plain(String(e))] = symbol }
        }
        return all
    }()

    private static let emojiBySymbol: [String: String] = [
        "leaf.fill": "🌱 🌿 🍃 🍀 ☘️ 🪴 🌵", "house.fill": "🏠 🏡 🏘️ 🛖", "briefcase.fill": "💼 👔",
        "building.2.fill": "🏢 🏛️ 🏦 🏬 🏭 🏙️", "graduationcap.fill": "🎓 🏫", "cart.fill": "🛒",
        "basket.fill": "🛍️ 🧺", "creditcard.fill": "💳", "lock.fill": "🔒 🔐", "key.fill": "🔑 🗝️", "wifi": "🛜",
        "desktopcomputer": "🖥️", "laptopcomputer": "💻 🧑‍💻 👨‍💻 👩‍💻", "iphone": "📱", "headphones": "🎧",
        "camera.fill": "📷 📸", "photo.fill": "🖼️", "mic.fill": "🎤 🎙️", "speaker.wave.2.fill": "🔊",
        "tv.fill": "📺", "gamecontroller.fill": "🎮 🕹️", "car.fill": "🚗 🚙 🏎️", "bicycle": "🚲 🚴", "bus.fill": "🚌",
        "ferry.fill": "⛵️ 🚢 ⛴️", "figure.walk": "🚶", "figure.run": "🏃", "cup.and.saucer.fill": "☕️ 🍵",
        "drop.fill": "💧 🌊", "snowflake": "❄️", "umbrella.fill": "☂️ ☔️", "tree.fill": "🌳 🌲 🌴",
        "mountain.2.fill": "🏔️ ⛰️ 🗻", "tent.fill": "⛺️ 🏕️", "location.fill": "📍", "tag.fill": "🏷️", "link": "🔗",
        "paperplane.fill": "🚀", "printer.fill": "🖨️", "scissors": "✂️", "pencil": "✏️ 🖊️ 📝",
        "paintbrush.pointed.fill": "🖌️", "sparkles": "✨", "crown.fill": "👑", "trophy.fill": "🏆",
        "medal.fill": "🏅 🥇", "target": "🎯", "puzzlepiece.fill": "🧩", "chart.bar.fill": "📊 📈 📉",
        "clock.fill": "🕐 ⏰", "hourglass": "⏳ ⌛️", "magnifyingglass": "🔍 🔎", "newspaper.fill": "📰 🗞️",
        "hammer.fill": "🔨", "stethoscope": "🩺", "cross.case.fill": "🏥", "pill.fill": "💊",
        "flask.fill": "🧪 ⚗️ 🔬", "atom": "⚛️", "cat.fill": "🐱 🐈", "dog.fill": "🐶 🐕", "fish.fill": "🐟 🐠",
        "bird.fill": "🐦", "tortoise.fill": "🐢", "star.fill": "⭐️ 🌟", "bookmark.fill": "🔖",
        "heart.fill": "❤️ 🧡 💛 💚 💙 💜 🖤 🤍 💖", "flag.fill": "🚩 🏁", "bolt.fill": "⚡️", "bell.fill": "🔔",
        "lightbulb.fill": "💡 🧠", "square.stack.3d.up.fill": "🗃️", "folder.fill": "📁 📂 🗂️",
        "tray.full.fill": "📥 📤", "calendar": "📅 📆 🗓️", "envelope.fill": "✉️ 📧 📩",
        "checkmark.square.fill": "✅ ☑️", "doc.fill": "📄 📃", "book.fill": "📖 📚 📕 📗 📘 📙",
        "ellipsis.bubble.fill": "💬 💭", "person.2.fill": "👥 👤 👪", "wrench.and.screwdriver.fill": "🛠️ 🔧 ⚒️",
        "oval.portrait.fill": "🥚", "moon.fill": "🌙 🌛", "sun.max.fill": "☀️ 🌞", "globe.americas.fill": "🪐",
        "cloud.fill": "☁️", "pawprint.fill": "🐾", "gift.fill": "🎁", "bed.double.fill": "🛏️",
        "fork.knife": "🍴 🍽️ 🍳", "dumbbell.fill": "🏋️", "airplane": "✈️ 🛫", "music.note": "🎵 🎶",
        "paintpalette.fill": "🎨", "video.fill": "🎥 📹", "bandage.fill": "🩹", "baseball.fill": "⚾️",
        "map.fill": "🗺️", "flame.fill": "🔥", "birthday.cake.fill": "🍕", "theatermasks.fill": "💀 ☠️",
        "scroll.fill": "🧾 📜", "hand.thumbsup.fill": "👍", "tram.fill": "🚆 🚊 🚇", "globe": "🌐 🌍 🌎 🌏",
        "location.north.circle.fill": "🧭", "gearshape.fill": "⚙️", "cube.fill": "📦", "eyeglasses": "👓 🕶️", "film": "🎬 🎞️",
        "wineglass.fill": "🍷", "mug.fill": "🍺 🍻", "tshirt.fill": "👕", "soccerball": "⚽️",
        "cloud.rain.fill": "🌧️", "shield.fill": "🛡️", "megaphone.fill": "📣 📢", "banknote.fill": "💰 💵 💸",
        "ladybug.fill": "🐛 🐞", "camera.macro": "🌸 🌼 🌻 🌺 🌷 💐",
    ]
}

extension Space {
    /// The space with its emoji turned into the icon that says the same, nil when it has none to turn.
    public var withEmojiAsIcon: Space? {
        guard case .emoji(let emoji) = icon, let symbol = SpaceIconGlyph.symbol(forEmoji: emoji) else { return nil }
        var space = self
        space.icon = .symbol(symbol)
        return space
    }
}
