import CoreServices
import Foundation

/// "!dic efímero": the definitions in the dictionaries turned on in macOS's Diccionario app
/// (Spanish ones first), read offline with Dictionary Services. Listing the dictionaries and
/// reading the entry's headword ("corriendo" → "correr") uses functions Dictionary Services
/// exports but doesn't declare; without them it falls back to the public call, which answers
/// with the first dictionary that has the word.
enum DictionaryLookup {
    struct Entry {
        /// The word the entry is under ("correr" for "corriendo").
        let headword: String
        let dictionary: String
        /// What it is, short and in Spanish ("Español", "Español – inglés"), for the list.
        let label: String
        /// The definitions, one sense per line, without the examples.
        let text: String
    }

    /// Lookups leave the main thread: the first one opens the dictionaries.
    static let queue = DispatchQueue(label: "miyucast.dictionary", qos: .userInitiated)

    /// `dict://palabra`: Diccionario opened at that word.
    static func url(for word: String) -> URL? {
        word.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed).flatMap { URL(string: "dict://" + $0) }
    }

    /// Off the main thread (`queue`).
    static func lookup(_ word: String, limit: Int = 6) -> [Entry] {
        let term = word as NSString as CFString
        let range = CFRange(location: 0, length: CFStringGetLength(term))
        guard let api = API.shared, let active = api.activeDictionaries()?.takeUnretainedValue() as [AnyObject]? else {
            guard let text = DCSCopyTextDefinition(nil, term, range)?.takeRetainedValue() as String? else { return [] }
            return [Entry(headword: word, dictionary: "Diccionario", label: "Diccionario",
                          text: tidy(text, headword: word, senses: false))]
        }
        let dictionaries = active.map { $0 as! DCSDictionary }
            .enumerated()
            .sorted { (rank(api, $0.element), $0.offset) < (rank(api, $1.element), $1.offset) }
            .map(\.element)
        var out: [Entry] = []
        for dict in dictionaries where out.count < limit {
            guard let text = DCSCopyTextDefinition(dict, term, range)?.takeRetainedValue() as String? else { continue }
            let records = api.records(dict, term, nil, nil)?.takeRetainedValue() as [AnyObject]?
            let headword = records?.first.flatMap { api.headword($0)?.takeUnretainedValue() as String? } ?? word
            let name = api.name(dict)?.takeUnretainedValue() as String? ?? "Diccionario"
            let language = api.shortName(dict)?.takeUnretainedValue() as String? ?? ""
            out.append(Entry(headword: headword, dictionary: name, label: label(language: language, name: name),
                             text: tidy(text, headword: headword, senses: rank(api, dict) == 0)))
        }
        return out
    }

    /// Spanish dictionaries first, then the bilingual ones with Spanish, then the rest.
    private static func rank(_ api: API, _ dict: DCSDictionary) -> Int {
        let language = api.shortName(dict)?.takeUnretainedValue() as String? ?? ""
        return language == "Spanish" ? 0 : language.contains("Spanish") ? 1 : 2
    }

    private static let languages = [
        "Spanish": "Español", "English": "Inglés", "French": "Francés", "German": "Alemán",
        "Italian": "Italiano", "Portuguese": "Portugués", "Japanese": "Japonés", "Korean": "Coreano",
        "Simplified Chinese": "Chino", "Traditional Chinese": "Chino tradicional", "Dutch": "Neerlandés",
        "Russian": "Ruso", "Arabic": "Árabe", "Hindi": "Hindi", "Swedish": "Sueco", "Turkish": "Turco",
    ]

    /// "Spanish" → "Español", "Spanish - English" → "Español – inglés", "English Thesaurus" →
    /// "Sinónimos en inglés"; anything else keeps the dictionary's name.
    static func label(language: String, name: String) -> String {
        if language.hasSuffix(" Thesaurus"), let l = languages[String(language.dropLast(10))] {
            return "Sinónimos en " + l.lowercased()
        }
        let parts = language.components(separatedBy: " - ").map { languages[$0] }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return name }
        let names = parts.compactMap { $0 }
        return names.count == 2 ? "\(names[0]) – \(names[1].lowercased())" : names.joined(separator: " – ")
    }

    // MARK: - Text

    private static let partBreak = try! NSRegularExpression(
        pattern: #"(?<=\.) (?=(?:verbo|nombre|adjetivo|adverbio|pronombre|preposición|conjunción|interjección|noun|verb|adjective|adverb|pronoun|preposition|conjunction|exclamation)\b)"#)
    private static let sections = ["ETIMOLOGÍA", "LOCUCIONES", "ORIGIN", "PHRASES", "PHRASAL VERBS", "DERIVATIVES", "USAGE"]
    private static let sectionBreak = try! NSRegularExpression(
        pattern: " (?=(?:" + sections.joined(separator: "|") + #")\b)"#)

    /// The entry as Dictionary Services gives it is one long line; this puts each section
    /// (etymology, origin…) on its own line. With `senses` (the Spanish dictionaries, whose
    /// entries follow "1 Definición: ejemplo | ejemplo. 2 …"), also each sense, without the
    /// examples, which the launcher has no room for. ↩ opens the full entry in Diccionario.
    static func tidy(_ text: String, headword: String, senses: Bool) -> String {
        var s = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // The headword is the row's title already ("efímero adjetivo…" → "adjetivo…").
        if s.range(of: headword, options: [.anchored, .caseInsensitive, .diacriticInsensitive]) != nil {
            s = String(s.dropFirst(headword.count)).trimmingCharacters(in: .whitespaces)
        }
        for re in senses ? [sectionBreak, partBreak] : [sectionBreak] {
            s = re.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: "\n")
        }
        if senses { s = breakSenses(s) }
        return s.split(separator: "\n").map { line -> String in
            let line = line.trimmingCharacters(in: .whitespaces)
            guard senses, !sections.contains(where: line.hasPrefix), let cut = line.range(of: ": ") else { return line }
            return line[..<cut.lowerBound].trimmingCharacters(in: .whitespaces) + "."
        }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// A line for each numbered sense. The numbers go in order ("1 … 2 … 3"), starting over at
    /// "1" after another part of speech, and only the next one counts: "sinónimo: rata 4
    /// Argentina…" breaks at 4, while "a 30 metros" inside a sense doesn't.
    private static func breakSenses(_ text: String) -> String {
        var next = 1
        var words: [Substring] = []
        for word in text.split(separator: " ", omittingEmptySubsequences: false) {
            let number = Int(word)
            if let number, number == next || (number == 1 && next > 1), !words.isEmpty {
                if words.last?.hasSuffix("\n") == false { words[words.count - 1] += "\n" }
                next = number + 1
            } else if let number, number == next {
                next = number + 1
            }
            words.append(word)
        }
        return words.joined(separator: " ").replacingOccurrences(of: "\n ", with: "\n")
    }

    // MARK: - Dictionary Services

    /// Functions Dictionary Services exports without declaring them in its headers.
    private struct API {
        typealias CopyArray = @convention(c) () -> Unmanaged<CFArray>?
        typealias DictString = @convention(c) (DCSDictionary) -> Unmanaged<CFString>?
        typealias CopyRecords = @convention(c) (DCSDictionary, CFString, UnsafeRawPointer?, UnsafeRawPointer?) -> Unmanaged<CFArray>?
        typealias RecordString = @convention(c) (CFTypeRef) -> Unmanaged<CFString>?

        let activeDictionaries: CopyArray
        let name: DictString
        let shortName: DictString
        let records: CopyRecords
        let headword: RecordString

        static let shared: API? = {
            let h = dlopen(nil, RTLD_NOW)
            func load<T>(_ symbol: String, as: T.Type) -> T? {
                dlsym(h, symbol).map { unsafeBitCast($0, to: T.self) }
            }
            guard let active = load("DCSGetActiveDictionaries", as: CopyArray.self),
                  let name = load("DCSDictionaryGetName", as: DictString.self),
                  let shortName = load("DCSDictionaryGetShortName", as: DictString.self),
                  let records = load("DCSCopyRecordsForSearchString", as: CopyRecords.self),
                  let headword = load("DCSRecordGetHeadword", as: RecordString.self) else { return nil }
            return API(activeDictionaries: active, name: name, shortName: shortName, records: records, headword: headword)
        }()
    }
}
