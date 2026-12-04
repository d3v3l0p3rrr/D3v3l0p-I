import UIKit
import os.log

// MARK: - Keyboard Key Model

struct KeyboardKey {
    let type: KeyType
    let displayText: String
    let secondaryText: String?
    let widthMultiplier: CGFloat

    enum KeyType: Equatable {
        case character(String)
        case backspace
        case space
        case returnKey
        case shift
        case capsLock
        case numbers
        case symbols
        case letters
        case emoji
        case globe
        case dictation
        case settings
        case translate
        case custom(String)
    }

    init(type: KeyType, displayText: String? = nil, secondaryText: String? = nil, widthMultiplier: CGFloat = 1.0) {
        self.type = type
        self.displayText = displayText ?? type.defaultDisplayText
        self.secondaryText = secondaryText
        self.widthMultiplier = widthMultiplier
    }
}

extension KeyboardKey.KeyType {
    var defaultDisplayText: String {
        switch self {
        case .character(let char): return char
        case .backspace: return "⌫"
        case .space: return "space"
        case .returnKey: return "return"
        case .shift: return "⇧"
        case .capsLock: return "⇪"
        case .numbers: return "123"
        case .symbols: return "#+="
        case .letters: return "ABC"
        case .emoji: return "😀"
        case .globe: return "🌐"
        case .dictation: return "🎤"
        case .settings: return "⚙️"
        case .translate: return "🌐⇄"
        case .custom(let action): return action
        }
    }
}

// MARK: - Keyboard Layouts

enum KeyboardLayout: String, CaseIterable {
    case systemDefault = "systemDefault"
    case qwerty = "qwerty"
    case qwertz = "qwertz"
    case azerty = "azerty"

    var letterRows: [[KeyboardKey]] {
        switch self {
        case .qwerty, .systemDefault:
            return [
                createRow("QWERTYUIOP"),
                createRow("ASDFGHJKL"),
                createRow("ZXCVBNM", withShift: true)
            ]
        case .qwertz:
            return [
                createRow("QWERTZUIOP"),
                createRow("ASDFGHJKL"),
                createRow("YXCVBNM", withShift: true)
            ]
        case .azerty:
            return [
                createRow("AZERTYUIOP"),
                createRow("QSDFGHJKLM"),
                createRow("WXCVBN", withShift: true)
            ]
        }
    }

    var numberRow: [KeyboardKey] {
        createRow("1234567890")
    }

    var symbolRows: [[KeyboardKey]] {
        [
            createRow("@#$%&*()"),
            createRow("[]{}<>|\\"),
            createRow("~`^_+-=")
        ]
    }

    private func createRow(_ chars: String, withShift: Bool = false) -> [KeyboardKey] {
        var keys = chars.map { KeyboardKey(type: .character(String($0))) }
        if withShift {
            keys.insert(KeyboardKey(type: .shift, widthMultiplier: 1.5), at: 0)
            keys.append(KeyboardKey(type: .backspace, widthMultiplier: 1.5))
        }
        return keys
    }
}

// MARK: - Emoji Categories

enum EmojiCategory: String, CaseIterable {
    case smileys = "😀"
    case animals = "🐶"
    case food = "🍎"
    case activities = "⚽"
    case travel = "🚗"
    case objects = "💡"
    case symbols = "❤️"
    case flags = "🏁"

    var emojis: [String] {
        switch self {
        case .smileys:
            return ["😀", "😃", "😄", "😁", "😆", "😅", "😂", "🤣", "😊", "😇", "🙂", "🙃", "😉", "😌", "😍", "🥰", "😘", "😗", "😙", "😚", "😋", "😛", "😝", "😜", "🤪", "🤨", "🧐", "🤓", "😎", "🤩", "🥳", "😏", "😒", "😞", "😔", "😟", "😕", "🙁", "☹️", "😣", "😖", "😫", "😩", "🥺", "😢", "😭", "😤", "😠", "😡", "🤬", "🤯", "😳", "🥵", "🥶", "😱", "😨", "😰", "😥", "😓", "🤗", "🤔", "🤭", "🤫", "🤥", "😶", "😐", "😑", "😬", "🙄", "😯", "😦", "😧", "😮", "😲", "🥱", "😴", "🤤", "😪", "😵", "🤐", "🥴", "🤢", "🤮", "🤧", "😷", "🤒", "🤕", "🤑", "🤠", "😈", "👿", "👹", "👺", "🤡", "💩", "👻", "💀", "☠️", "👽", "👾", "🤖", "🎃", "😺", "😸", "😹", "😻", "😼", "😽", "🙀", "😿", "😾"]
        case .animals:
            return ["🐶", "🐱", "🐭", "🐹", "🐰", "🦊", "🐻", "🐼", "🐻‍❄️", "🐨", "🐯", "🦁", "🐮", "🐷", "🐽", "🐸", "🐵", "🙈", "🙉", "🙊", "🐒", "🐔", "🐧", "🐦", "🐤", "🐣", "🐥", "🦆", "🦅", "🦉", "🦇", "🐺", "🐗", "🐴", "🦄", "🐝", "🪱", "🐛", "🦋", "🐌", "🐞", "🐜", "🪰", "🪲", "🪳", "🦟", "🦗", "🕷️", "🕸️", "🦂", "🐢", "🐍", "🦎", "🦖", "🦕", "🐙", "🦑", "🦐", "🦞", "🦀", "🐡", "🐠", "🐟", "🐬", "🐳", "🐋", "🦈", "🐊", "🐅", "🐆", "🦓", "🦍", "🦧", "🦣", "🐘", "🦛", "🦏", "🐪", "🐫", "🦒", "🦘", "🦬", "🐃", "🐂", "🐄", "🐎", "🐖", "🐏", "🐑", "🦙", "🐐", "🦌", "🐕", "🐩", "🦮", "🐕‍🦺", "🐈", "🐈‍⬛", "🐓", "🦃", "🦚", "🦜", "🦢", "🦩", "🕊️", "🐇", "🦝", "🦨", "🦡", "🦫", "🦦", "🦥", "🐁", "🐀", "🐿️", "🦔"]
        case .food:
            return ["🍎", "🍏", "🍐", "🍊", "🍋", "🍋‍🟢", "🍌", "🍉", "🍇", "🍓", "🫐", "🍈", "🍒", "🍑", "🥭", "🍍", "🥥", "🥝", "🍅", "🍆", "🥑", "🥦", "🥬", "🥒", "🌶️", "🫑", "🌽", "🥕", "🫒", "🧄", "🧅", "🥔", "🍠", "🥐", "🥯", "🍞", "🥖", "🥨", "🧀", "🥚", "🍳", "🧈", "🥞", "🧇", "🥓", "🥩", "🍗", "🍖", "🦴", "🌭", "🍔", "🍟", "🍕", "🥪", "🥙", "🧆", "🌮", "🌯", "🫔", "🥗", "🥘", "🥫", "🍝", "🍜", "🍲", "🍛", "🍣", "🍱", "🥟", "🦪", "🍤", "🍙", "🍚", "🍘", "🍥", "🥠", "🥮", "🍢", "🍡", "🍧", "🍨", "🍦", "🥧", "🧁", "🍰", "🎂", "🍮", "🍭", "🍬", "🍫", "🍩", "🍪", "🌰", "🥜", "🍯", "🥛", "🍼", "☕", "🫖", "🍵", "🧃", "🥤", "🧋", "🍶", "🍺", "🍻", "🥂", "🍷", "🥃", "🍸", "🍹", "🧉", "🧊", "🥢"]
        case .activities:
            return ["⚽", "🏀", "🏈", "⚾", "🥎", "🎾", "🏐", "🏉", "🥏", "🎱", "🪀", "🏓", "🏸", "🏒", "🏑", "🥍", "🏏", "🪃", "🥅", "⛳", "🪁", "🏹", "🎣", "🤿", "🥊", "🥋", "🎽", "🛹", "🛷", "⛸️", "🥌", "🎿", "⛷️", "🏂", "🪂", "🏋️‍♂️", "🤼‍♂️", "🤸‍♂️", "⛹️‍♂️", "🏌️‍♂️", "🏇", "🧘‍♂️", "🏄‍♂️", "🏊‍♂️", "🤽‍♂️", "🚣‍♂️", "🧗‍♂️", "🚴‍♂️", "🚵‍♂️", "🏎️", "🏍️", "🏁", "🎮", "🕹️", "🎰", "🎲", "🧩", "🎯", "🎳", "🎴", "🃏", "🀄", "🎭", "🖼️", "🎨", "🧵", "🪡", "🧶", "🪢", "🎧", "🎤", "🎹", "🪗", "🎷", "🎺", "🎸", "🪕", "🪘", "📯", "🎼", "🎵", "🎶", "🎙️", "🎚️", "🎛️", "🎬", "🎞️", "📽️", "🎟️", "🎫", "🎪", "🤹‍♂️", "🎪", "🤹‍♂️", "🎪", "🎪", "🎪"]
        case .travel:
            return ["🚗", "🚕", "🚙", "🚌", "🚎", "🏎️", "🚓", "🚑", "🚒", "🚐", "🛻", "🚚", "🚛", "🚜", "🦯", "🦽", "🦼", "🛴", "🚲", "🛵", "🏍️", "🛺", "🚨", "🚔", "🚍", "🚘", "🚖", "🛩️", "🛫", "🛬", "🛩️", "✈️", "🛫", "🛬", "🚀", "🛸", "🛰️", "💺", "⛽", "🚧", "🚦", "🚥", "🚏", "🗺️", "🗿", "🗽", "🗼", "🏰", "🏯", "🏟️", "🎡", "🎢", "🎠", "⛲", "⛱️", "🏖️", "🏝️", "🏜️", "🌋", "⛰️", "🏔️", "🗻", "🏕️", "⛺", "🏖️", "🏝️", "🏜️", "🌋", "⛰️", "🏔️", "🗻", "🏕️", "⛺", "🏖️", "🏝️"]
        case .objects:
            return ["💡", "🔦", "🕯️", "🪔", "🧯", "🛢️", "💸", "💵", "💴", "💶", "💷", "🪙", "💰", "💳", "🧾", "💹", "✉️", "📧", "📨", "📩", "📤", "📥", "📦", "📫", "📪", "📬", "📭", "📮", "🗳️", "✏️", "✒️", "🖋️", "🖊️", "🖌️", "🖍️", "📝", "💼", "📁", "📂", "🗂️", "📅", "📆", "🗒️", "🗓️", "📇", "📈", "📉", "📊", "📋", "📌", "📍", "📎", "🖇️", "📏", "📐", "✂️", "🗃️", "🗄️", "🗑️", "🔒", "🔓", "🔏", "🔐", "🔑", "🗝️", "🔨", "🪓", "⛏️", "⚒️", "🛠️", "🗡️", "⚔️", "🔫", "🪃", "🏹", "🛡️", "🪚", "🔧", "🔩", "⚙️", "🗜️", "⚖️", "🦯", "🔗", "⛓️", "🪝", "🧰", "🧲", "🧪", "🧫", "🧬", "🔬", "🔭", "📡", "💉", "🩸", "💊", "🩹", "🩺", "🩻", "🚪", "🛗", "🪞", "🪟", "🛏️", "🛋️", "🪑", "🚽", "🪠", "🚿", "🛁", "🪤", "🪒", "🧴", "🧷", "🧹", "🧺", "🧻", "🪣", "🧼", "🫧", "🪥", "🧽", "🧯", "🛒", "🚬", "⚰️", "🪦", "⚱️", "🧿", "🪬", "🗿", "🪧", "🪧"]
        case .symbols:
            return ["❤️", "🧡", "💛", "💚", "💙", "💜", "🖤", "🤍", "🤎", "💔", "❣️", "💕", "💞", "💓", "💗", "💖", "💘", "💝", "💟", "☮️", "✝️", "☪️", "🕉️", "☸️", "✡️", "🔯", "🕎", "☯️", "☦️", "🛐", "⛎", "♈", "♉", "♊", "♋", "♌", "♍", "♎", "♏", "♐", "♑", "♒", "♓", "⛎", "🔀", "🔁", "🔂", "▶️", "⏩", "⏭️", "⏯️", "◀️", "⏪", "⏮️", "🔼", "⏫", "🔽", "⏬", "⏸️", "⏹️", "⏺️", "⏏️", "🎦", "🔅", "🔆", "📶", "📳", "📴", "♀️", "♂️", "⚧", "✖️", "➕", "➖", "➗", "♾️", "‼️", "⁉️", "❓", "❔", "❕", "❗", "〰️", "💱", "💲", "⚕️", "♻️", "⚜️", "🔱", "📛", "🔰", "⭕", "✅", "☑️", "✔️", "✳️", "✴️", "❇️", "©️", "®️", "™️", "#️⃣", "*️⃣", "0️⃣", "1️⃣", "2️⃣", "3️⃣", "4️⃣", "5️⃣", "6️⃣", "7️⃣", "8️⃣", "9️⃣", "🔟"]
        case .flags:
            return ["🏁", "🚩", "🎌", "🏴", "🏳️", "🏳️‍🌈", "🏳️‍⚧️", "🏴‍☠️", "🇦🇨", "🇦🇩", "🇦🇪", "🇦🇫", "🇦🇬", "🇦🇮", "🇦🇱", "🇦🇲", "🇦🇴", "🇦🇶", "🇦🇷", "🇦🇸", "🇦🇹", "🇦🇺", "🇦🇼", "🇦🇽", "🇦🇿", "🇧🇦", "🇧🇧", "🇧🇩", "🇧🇪", "🇧🇫", "🇧🇬", "🇧🇭", "🇧🇮", "🇧🇯", "🇧🇱", "🇧🇲", "🇧🇳", "🇧🇴", "🇧🇶", "🇧🇷", "🇧🇸", "🇧🇹", "🇧🇻", "🇧🇼", "🇧🇾", "🇧🇿", "🇨🇦", "🇨🇨", "🇨🇩", "🇨🇫", "🇨🇬", "🇨🇭", "🇨🇮", "🇨🇰", "🇨🇱", "🇨🇲", "🇨🇳", "🇨🇴", "🇨🇵", "🇨🇷", "🇨🇺", "🇨🇻", "🇨🇼", "🇨🇽", "🇨🇾", "🇨🇿", "🇩🇪", "🇩🇬", "🇩🇯", "🇩🇰", "🇩🇲", "🇩🇴", "🇩🇿", "🇪🇦", "🇪🇨", "🇪🇪", "🇪🇬", "🇪🇭", "🇪🇷", "🇪🇸", "🇪🇹", "🇪🇺", "🇫🇮", "🇫🇯", "🇫🇰", "🇫🇲", "🇫🇴", "🇫🇷", "🇬🇦", "🇬🇧", "🇬🇩", "🇬🇪", "🇬🇫", "🇬🇬", "🇬🇭", "🇬🇮", "🇬🇱", "🇬🇲", "🇬🇳", "🇬🇵", "🇬🇶", "🇬🇷", "🇬🇸", "🇬🇹", "🇬🇺", "🇬🇼", "🇬🇾", "🇭🇰", "🇭🇳", "🇭🇷", "🇭🇹", "🇭🇺", "🇮🇨", "🇮🇩", "🇮🇪", "🇮🇱", "🇮🇲", "🇮🇳", "🇮🇴", "🇮🇶", "🇮🇷", "🇮🇸", "🇮🇹", "🇯🇪", "🇯🇲", "🇯🇴", "🇯🇵", "🇰🇪", "🇰🇬", "🇰🇭", "🇰🇮", "🇰🇲", "🇰🇳", "🇰🇵", "🇰🇷", "🇰🇼", "🇰🇾", "🇰🇿", "🇱🇦", "🇱🇧", "🇱🇨", "🇱🇮", "🇱🇰", "🇱🇷", "🇱🇸", "🇱🇹", "🇱🇺", "🇱🇻", "🇱🇾", "🇲🇦", "🇲🇨", "🇲🇩", "🇲🇪", "🇲🇫", "🇲🇬", "🇲🇭", "🇲🇰", "🇲🇱", "🇲🇲", "🇲🇳", "🇲🇴", "🇲🇵", "🇲🇶", "🇲🇷", "🇲🇸", "🇲🇹", "🇲🇺", "🇲🇻", "🇲🇼", "🇲🇽", "🇲🇾", "🇲🇿", "🇳🇦", "🇳🇨", "🇳🇪", "🇳🇫", "🇳🇬", "🇳🇮", "🇳🇱", "🇳🇴", "🇳🇵", "🇳🇷", "🇳🇺", "🇳🇿", "🇴🇲", "🇵🇦", "🇵🇪", "🇵🇫", "🇵🇬", "🇵🇭", "🇵🇰", "🇵🇱", "🇵🇲", "🇵🇳", "🇵🇷", "🇵🇸", "🇵🇹", "🇵🇼", "🇵🇾", "🇶🇦", "🇷🇪", "🇷🇴", "🇷🇸", "🇷🇺", "🇷🇼", "🇸🇦", "🇸🇧", "🇸🇨", "🇸🇩", "🇸🇪", "🇸🇬", "🇸🇭", "🇸🇮", "🇸🇯", "🇸🇰", "🇸🇱", "🇸🇲", "🇸🇳", "🇸🇴", "🇸🇷", "🇸🇸", "🇸🇹", "🇸🇻", "🇸🇽", "🇸🇾", "🇸🇿", "🇹🇦", "🇹🇨", "🇹🇩", "🇹🇫", "🇹🇬", "🇹🇭", "🇹🇯", "🇹🇰", "🇹🇱", "🇹🇲", "🇹🇳", "🇹🇴", "🇹🇷", "🇹🇹", "🇹🇻", "🇹🇼", "🇹🇿", "🇺🇦", "🇺🇬", "🇺🇲", "🇺🇳", "🇺🇸", "🇺🇾", "🇺🇿", "🇻🇦", "🇻🇨", "🇻🇪", "🇻🇬", "🇻🇮", "🇻🇳", "🇻🇺", "🇼🇫", "🇼🇸", "🇽🇰", "🇾🇪", "🇾🇹", "🇿🇦", "🇿🇲", "🇿🇼"]
        }
    }
}

// MARK: - Keyboard View Delegate

protocol KeyboardViewDelegate: AnyObject {
    func handleKeyPress(_ key: KeyboardKey)
}

// MARK: - Keyboard View

final class KeyboardView: UIView {
    private let logger = Logger(subsystem: "com.russianlocalizer.keyboard", category: "KeyboardView")

    weak var delegate: KeyboardViewDelegate?

    // Layout
    private var currentLayout: KeyboardLayout = .systemDefault
    private var currentPage: KeyboardPage = .letters
    private var isShiftActive = false
    private var isCapsLockActive = false

    // UI Components
    private var mainStackView: UIStackView!
    private var pageViews: [KeyboardPage: UIView] = [:]
    private var emojiCollectionView: UICollectionView!
    private var emojiCategories: [EmojiCategory] = EmojiCategory.allCases
    private var currentEmojiCategoryIndex = 0
    private var categoryButtons: [UIButton] = []

    // Key buttons for animation
    private var keyButtons: [UIButton] = []

    // Appearance
    private var isDarkMode = false

    // MARK: - Initialization

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupView()
    }

    private func setupView() {
        backgroundColor = UIColor.systemBackground
        mainStackView = UIStackView()
        mainStackView.axis = .vertical
        mainStackView.distribution = .fillEqually
        mainStackView.spacing = 4
        mainStackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(mainStackView)

        NSLayoutConstraint.activate([
            mainStackView.topAnchor.constraint(equalTo: topAnchor, constant: 4),
            mainStackView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            mainStackView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            mainStackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -4)
        ])

        createAllPages()
        showPage(.letters)
    }

    // MARK: - Page Creation

    private func createAllPages() {
        pageViews[.letters] = createLettersPage()
        pageViews[.numbers] = createNumbersPage()
        pageViews[.symbols] = createSymbolsPage()
        pageViews[.emoji] = createEmojiPage()
    }

    private func createLettersPage() -> UIView {
        let container = UIView()
        let stackView = UIStackView()
        stackView.axis = .vertical
        stackView.distribution = .fillEqually
        stackView.spacing = 4
        stackView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: container.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        // Get layout-specific letter rows
        let letterRows = currentLayout.letterRows

        for (rowIndex, rowKeys) in letterRows.enumerated() {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.distribution = .fillProportionally
            rowStack.spacing = 4
            stackView.addArrangedSubview(rowStack)

            for key in rowKeys {
                let button = createKeyButton(for: key)
                rowStack.addArrangedSubview(button)
            }
        }

        // Bottom row with special keys
        let bottomRow = UIStackView()
        bottomRow.axis = .horizontal
        bottomRow.distribution = .fillProportionally
        bottomRow.spacing = 4
        stackView.addArrangedSubview(bottomRow)

        let bottomKeys: [KeyboardKey] = [
            KeyboardKey(type: .globe, widthMultiplier: 1.2),
            KeyboardKey(type: .dictation, widthMultiplier: 1.2),
            KeyboardKey(type: .numbers, widthMultiplier: 1.2),
            KeyboardKey(type: .space, widthMultiplier: 4.0),
            KeyboardKey(type: .translate, widthMultiplier: 1.5),
            KeyboardKey(type: .returnKey, widthMultiplier: 1.5),
            KeyboardKey(type: .backspace, widthMultiplier: 1.5)
        ]

        for key in bottomKeys {
            let button = createKeyButton(for: key)
            bottomRow.addArrangedSubview(button)
        }

        return container
    }

    private func createNumbersPage() -> UIView {
        let container = UIView()
        let stackView = UIStackView()
        stackView.axis = .vertical
        stackView.distribution = .fillEqually
        stackView.spacing = 4
        stackView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: container.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        // Number row
        let numberRow = UIStackView()
        numberRow.axis = .horizontal
        numberRow.distribution = .fillEqually
        numberRow.spacing = 4
        stackView.addArrangedSubview(numberRow)

        for char in "1234567890" {
            let button = createKeyButton(for: KeyboardKey(type: .character(String(char))))
            numberRow.addArrangedSubview(button)
        }

        // Symbol rows
        let symbolRows = currentLayout.symbolRows
        for rowKeys in symbolRows {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.distribution = .fillEqually
            rowStack.spacing = 4
            stackView.addArrangedSubview(rowStack)

            for key in rowKeys {
                let button = createKeyButton(for: key)
                rowStack.addArrangedSubview(button)
            }
        }

        // Bottom row
        let bottomRow = UIStackView()
        bottomRow.axis = .horizontal
        bottomRow.distribution = .fillProportionally
        bottomRow.spacing = 4
        stackView.addArrangedSubview(bottomRow)

        let bottomKeys: [KeyboardKey] = [
            KeyboardKey(type: .globe, widthMultiplier: 1.2),
            KeyboardKey(type: .dictation, widthMultiplier: 1.2),
            KeyboardKey(type: .letters, widthMultiplier: 1.2),
            KeyboardKey(type: .space, widthMultiplier: 4.0),
            KeyboardKey(type: .translate, widthMultiplier: 1.5),
            KeyboardKey(type: .returnKey, widthMultiplier: 1.5),
            KeyboardKey(type: .backspace, widthMultiplier: 1.5)
        ]

        for key in bottomKeys {
            let button = createKeyButton(for: key)
            bottomRow.addArrangedSubview(button)
        }

        return container
    }

    private func createSymbolsPage() -> UIView {
        let container = UIView()
        let stackView = UIStackView()
        stackView.axis = .vertical
        stackView.distribution = .fillEqually
        stackView.spacing = 4
        stackView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(stackView)

        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(equalTo: container.topAnchor),
            stackView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stackView.bottomAnchor.constraint(equalTo: container.bottomAnchor)
        ])

        // Additional symbol rows
        let extraSymbols: [[String]] = [
            ["[", "]", "{", "}", "#", "%", "^", "*", "+", "="],
            ["_", "\\", "|", "~", "<", ">", "€", "£", "¥", "•"],
            [".", ",", "?", "!", "'", "\"", ";", ":", "(", ")"]
        ]

        for rowChars in extraSymbols {
            let rowStack = UIStackView()
            rowStack.axis = .horizontal
            rowStack.distribution = .fillEqually
            rowStack.spacing = 4
            stackView.addArrangedSubview(rowStack)

            for char in rowChars {
                let button = createKeyButton(for: KeyboardKey(type: .character(char)))
                rowStack.addArrangedSubview(button)
            }
        }

        // Bottom row
        let bottomRow = UIStackView()
        bottomRow.axis = .horizontal
        bottomRow.distribution = .fillProportionally
        bottomRow.spacing = 4
        stackView.addArrangedSubview(bottomRow)

        let bottomKeys: [KeyboardKey] = [
            KeyboardKey(type: .globe, widthMultiplier: 1.2),
            KeyboardKey(type: .dictation, widthMultiplier: 1.2),
            KeyboardKey(type: .numbers, widthMultiplier: 1.2),
            KeyboardKey(type: .space, widthMultiplier: 4.0),
            KeyboardKey(type: .translate, widthMultiplier: 1.5),
            KeyboardKey(type: .returnKey, widthMultiplier: 1.5),
            KeyboardKey(type: .backspace, widthMultiplier: 1.5)
        ]

        for key in bottomKeys {
            let button = createKeyButton(for: key)
            bottomRow.addArrangedSubview(button)
        }

        return container
    }

    private func createEmojiPage() -> UIView {
        let container = UIView()

        // Category selector
        let categoryScrollView = UIScrollView()
        categoryScrollView.showsHorizontalScrollIndicator = false
        categoryScrollView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(categoryScrollView)

        let categoryStack = UIStackView()
        categoryStack.axis = .horizontal
        categoryStack.spacing = 8
        categoryStack.translatesAutoresizingMaskIntoConstraints = false
        categoryScrollView.addSubview(categoryStack)

        NSLayoutConstraint.activate([
            categoryScrollView.topAnchor.constraint(equalTo: container.topAnchor),
            categoryScrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            categoryScrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            categoryScrollView.heightAnchor.constraint(equalToConstant: 44),

            categoryStack.topAnchor.constraint(equalTo: categoryScrollView.topAnchor),
            categoryStack.leadingAnchor.constraint(equalTo: categoryScrollView.leadingAnchor, constant: 8),
            categoryStack.trailingAnchor.constraint(equalTo: categoryScrollView.trailingAnchor, constant: -8),
            categoryStack.bottomAnchor.constraint(equalTo: categoryScrollView.bottomAnchor),
            categoryStack.heightAnchor.constraint(equalTo: categoryScrollView.heightAnchor)
        ])

        for (index, category) in emojiCategories.enumerated() {
            let button = UIButton(type: .system)
            button.setTitle(category.rawValue, for: .normal)
            button.titleLabel?.font = .systemFont(ofSize: 24)
            button.tag = index
            button.addTarget(self, action: #selector(emojiCategorySelected(_:)), for: .touchUpInside)
            button.translatesAutoresizingMaskIntoConstraints = false
            button.widthAnchor.constraint(equalToConstant: 44).isActive = true
            categoryStack.addArrangedSubview(button)
            categoryButtons.append(button)
        }

        // Emoji collection view
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 4
        layout.minimumLineSpacing = 4
        layout.sectionInset = UIEdgeInsets(top: 4, left: 8, bottom: 4, right: 8)
        let itemWidth = (UIScreen.main.bounds.width - 32) / 8
        layout.itemSize = CGSize(width: itemWidth, height: itemWidth)

        emojiCollectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
        emojiCollectionView.backgroundColor = .clear
        emojiCollectionView.dataSource = self
        emojiCollectionView.delegate = self
        emojiCollectionView.register(EmojiCell.self, forCellWithReuseIdentifier: "EmojiCell")
        emojiCollectionView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(emojiCollectionView)

        NSLayoutConstraint.activate([
            emojiCollectionView.topAnchor.constraint(equalTo: categoryScrollView.bottomAnchor),
            emojiCollectionView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            emojiCollectionView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            emojiCollectionView.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -50)
        ])

        // Bottom row for emoji page
        let bottomRow = UIStackView()
        bottomRow.axis = .horizontal
        bottomRow.distribution = .fillProportionally
        bottomRow.spacing = 4
        bottomRow.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(bottomRow)

        NSLayoutConstraint.activate([
            bottomRow.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            bottomRow.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            bottomRow.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            bottomRow.heightAnchor.constraint(equalToConstant: 50)
        ])

        let bottomKeys: [KeyboardKey] = [
            KeyboardKey(type: .globe, widthMultiplier: 1.2),
            KeyboardKey(type: .dictation, widthMultiplier: 1.2),
            KeyboardKey(type: .letters, widthMultiplier: 1.2),
            KeyboardKey(type: .space, widthMultiplier: 4.0),
            KeyboardKey(type: .translate, widthMultiplier: 1.5),
            KeyboardKey(type: .returnKey, widthMultiplier: 1.5),
            KeyboardKey(type: .backspace, widthMultiplier: 1.5)
        ]

        for key in bottomKeys {
            let button = createKeyButton(for: key)
            bottomRow.addArrangedSubview(button)
        }

        // Select first category by default
        updateEmojiCategorySelection(0)

        return container
    }

    // MARK: - Key Button Creation

    private func createKeyButton(for key: KeyboardKey) -> UIButton {
        let button = KeyboardButton(type: .system)
        button.key = key
        button.titleLabel?.font = .systemFont(ofSize: 22, weight: .medium)
        button.setTitle(key.displayText, for: .normal)
        button.addTarget(self, action: #selector(keyPressed(_:)), for: .touchUpInside)
        button.addTarget(self, action: #selector(keyTouchDown(_:)), for: [.touchDown, .touchDragEnter])
        button.addTarget(self, action: #selector(keyTouchUp(_:)), for: [.touchUpInside, .touchDragExit, .touchCancel])
        button.layer.cornerRadius = 6
        button.layer.masksToBounds = true
        button.translatesAutoresizingMaskIntoConstraints = false
        button.heightAnchor.constraint(equalToConstant: 48).isActive = true

        // Store width multiplier for layout
        button.widthMultiplier = key.widthMultiplier

        keyButtons.append(button)
        updateButtonAppearance(button)

        return button
    }

    // MARK: - Button Actions

    @objc private func keyPressed(_ sender: KeyboardButton) {
        guard let key = sender.key else { return }

        // Animate press
        animateKeyPress(sender)

        // Handle special keys
        switch key.type {
        case .shift:
            // Handled by delegate
            break
        case .capsLock:
            // Handled by delegate
            break
        case .numbers, .symbols, .letters, .emoji:
            // Page switching handled by delegate
            break
        default:
            break
        }

        delegate?.handleKeyPress(key)
    }

    @objc private func keyTouchDown(_ sender: KeyboardButton) {
        sender.alpha = 0.7
        sender.transform = CGAffineTransform(scaleX: 0.95, y: 0.95)
    }

    @objc private func keyTouchUp(_ sender: KeyboardButton) {
        UIView.animate(withDuration: 0.1) {
            sender.alpha = 1.0
            sender.transform = .identity
        }
    }

    private func animateKeyPress(_ button: UIButton) {
        UIView.animate(withDuration: 0.05, animations: {
            button.transform = CGAffineTransform(scaleX: 0.9, y: 0.9)
            button.alpha = 0.5
        }) { _ in
            UIView.animate(withDuration: 0.05) {
                button.transform = .identity
                button.alpha = 1.0
            }
        }
    }

    @objc private func emojiCategorySelected(_ sender: UIButton) {
        let index = sender.tag
        currentEmojiCategoryIndex = index
        updateEmojiCategorySelection(index)
        emojiCollectionView.reloadData()
        emojiCollectionView.scrollToItem(at: IndexPath(item: 0, section: 0), at: .top, animated: true)
    }

    private func updateEmojiCategorySelection(_ index: Int) {
        for (i, button) in categoryButtons.enumerated() {
            let isSelected = i == index
            button.backgroundColor = isSelected ? UIColor.systemBlue.withAlphaComponent(0.2) : .clear
            button.layer.cornerRadius = 8
        }
    }

    // MARK: - Public Methods

    func setLayout(_ layout: KeyboardLayout) {
        currentLayout = layout
        recreateLettersPage()
    }

    func setPage(_ page: KeyboardPage) {
        currentPage = page
        showPage(page)
    }

    func updateShiftState(_ isShift: Bool, isCapsLock: Bool) {
        isShiftActive = isShift
        isCapsLockActive = isCapsLock

        // Update letter key titles
        for button in keyButtons {
            if case .character(let char) = button.key?.type {
                let newChar = (isShift || isCapsLock) ? char.uppercased() : char.lowercased()
                button.setTitle(newChar, for: .normal)
            }
        }

        // Update shift key appearance
        for button in keyButtons {
            if case .shift = button.key?.type {
                updateShiftKeyAppearance(button, isActive: isShift, isCapsLock: isCapsLock)
            }
        }
    }

    func updateAppearance(for traitCollection: UITraitCollection) {
        isDarkMode = traitCollection.userInterfaceStyle == .dark
        for button in keyButtons {
            updateButtonAppearance(button)
        }
        backgroundColor = isDarkMode ? UIColor.systemBackground : UIColor.systemBackground
        emojiCollectionView?.backgroundColor = .clear
        emojiCollectionView?.reloadData()
    }

    // MARK: - Private Helpers

    private func showPage(_ page: KeyboardPage) {
        // Remove current page
        mainStackView.arrangedSubviews.forEach { $0.removeFromSuperview() }

        // Add new page
        if let pageView = pageViews[page] {
            mainStackView.addArrangedSubview(pageView)
        }
    }

    private func recreateLettersPage() {
        pageViews[.letters] = createLettersPage()
        if currentPage == .letters {
            showPage(.letters)
        }
    }

    private func updateButtonAppearance(_ button: KeyboardButton) {
        let isSpecial = button.key?.type.isSpecialKey ?? false

        if isDarkMode {
            button.backgroundColor = isSpecial ? UIColor.systemGray5 : UIColor.systemGray6
            button.setTitleColor(.label, for: .normal)
        } else {
            button.backgroundColor = isSpecial ? UIColor.systemGray4 : UIColor.systemBackground
            button.setTitleColor(.label, for: .normal)
        }

        button.layer.borderWidth = isDarkMode ? 0.5 : 0.3
        button.layer.borderColor = UIColor.separator.cgColor
    }

    private func updateShiftKeyAppearance(_ button: UIButton, isActive: Bool, isCapsLock: Bool) {
        if isCapsLock {
            button.backgroundColor = UIColor.systemBlue
            button.setTitleColor(.white, for: .normal)
            button.layer.borderColor = UIColor.systemBlue.cgColor
        } else if isActive {
            button.backgroundColor = isDarkMode ? UIColor.systemGray3 : UIColor.systemGray2
            button.setTitleColor(.label, for: .normal)
        } else {
            updateButtonAppearance(button as! KeyboardButton)
        }
    }
}

// MARK: - Custom Button Class

private class KeyboardButton: UIButton {
    var key: KeyboardKey?
    var widthMultiplier: CGFloat = 1.0
}

// MARK: - Emoji Cell

private class EmojiCell: UICollectionViewCell {
    let label = UILabel()

    override init(frame: CGRect) {
        super.init(frame: frame)
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 28)
        label.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(label)
        NSLayoutConstraint.activate([
            label.centerXAnchor.constraint(equalTo: contentView.centerXAnchor),
            label.centerYAnchor.constraint(equalTo: contentView.centerYAnchor)
        ])
        contentView.layer.cornerRadius = 8
        contentView.layer.masksToBounds = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(with emoji: String) {
        label.text = emoji
    }

    override var isHighlighted: Bool {
        didSet {
            contentView.backgroundColor = isHighlighted ? UIColor.systemGray4 : .clear
            transform = isHighlighted ? CGAffineTransform(scaleX: 0.9, y: 0.9) : .identity
        }
    }
}

// MARK: - UICollectionView DataSource & Delegate

extension KeyboardView: UICollectionViewDataSource, UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        let category = emojiCategories[currentEmojiCategoryIndex]
        return category.emojis.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "EmojiCell", for: indexPath) as! EmojiCell
        let category = emojiCategories[currentEmojiCategoryIndex]
        cell.configure(with: category.emojis[indexPath.item])
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        let category = emojiCategories[currentEmojiCategoryIndex]
        let emoji = category.emojis[indexPath.item]
        let key = KeyboardKey(type: .character(emoji))
        delegate?.handleKeyPress(key)
    }
}

// MARK: - Keyboard Page Enum

enum KeyboardPage: String, CaseIterable {
    case letters = "letters"
    case numbers = "numbers"
    case symbols = "symbols"
    case emoji = "emoji"
}

extension KeyboardKey.KeyType {
    var isSpecialKey: Bool {
        switch self {
        case .shift, .capsLock, .backspace, .returnKey, .space, .globe, .dictation, .numbers, .symbols, .letters, .emoji, .settings, .translate:
            return true
        default:
            return false
        }
    }
}