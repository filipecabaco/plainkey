import Foundation

/// The code keys' languages. Built into both the app, which lists
/// them, and the keyboard, which shows the chosen ones.
enum CodeLanguage: String, CaseIterable, Identifiable {
    case bash, c, cpp, csharp, css, dart, elixir, go, html, java, javascript, kotlin, markdown, php, python, ruby, rust, sql, swift, typescript

    var id: Self { self }

    /// On when the user chose this language in the app.
    var setting: Setting<Bool> { .init("programmerLanguage-" + rawValue, usual: false) }

    var name: String {
        switch self {
        case .cpp: "C++"
        case .csharp: "C#"
        case .css, .html, .php, .sql: rawValue.uppercased()
        case .javascript: "JavaScript"
        case .typescript: "TypeScript"
        default: rawValue.prefix(1).uppercased() + rawValue.dropFirst()
        }
    }

    /// For the keyboard's bar.
    var shortName: String {
        switch self {
        case .javascript: "JS"
        case .markdown: "MD"
        case .typescript: "TS"
        default: name
        }
    }

    /// Fifteen to a page, so the most typed come first. ␣ is a space inside one.
    var keywords: [String] { source.split(separator: " ").map { $0.replacingOccurrences(of: "␣", with: " ") } }

    private var source: String {
        switch self {
        case .bash: #"cd ls echo grep cat && || >> $( ~/ sudo mkdir rm cp mv if then else elif fi for in do done while case esac function return exit [[ ]] ${ $? $@ export local read source chmod sed awk curl 2>&1 #!/bin/bash"#
        case .c: "int char void return if else for while #include #define struct NULL const static sizeof printf malloc free -> && || == != ++ switch case break default continue do typedef enum union unsigned long short float double size_t bool true false extern goto #ifdef #ifndef #endif"
        case .cpp: "auto const return if else for while class std:: :: -> && || == != #include int void bool string vector true false nullptr public private protected virtual override template typename namespace using struct new delete this static constexpr switch case break default continue try catch throw std::cout std::move std::unique_ptr double char unsigned enum operator"
        case .csharp: "var public private return if else for foreach while class => && || == != new string int bool void null true false this using namespace static async await Task get; set; readonly protected override virtual interface record struct enum switch case break default try catch throw finally in out ref is as Console.WriteLine"
        case .css: "display: flex; grid; color: background: margin: padding: width: height: border: font-size: px rem % var(-- position: absolute; relative; top: left: right: bottom: gap: align-items: justify-content: center; none; auto; border-radius: box-shadow: opacity: overflow: hidden; transition: transform: z-index: font-weight: line-height: text-align: :hover ::before ::after @media !important calc("
        case .dart: "final var const return if else for while class => ?? && || == != void String int double bool List Map null true false this super new import extends implements with mixin abstract static late required async await Future Stream switch case break default try catch finally throw is as in enum override print Widget build"
        case .elixir: "def do end |> -> defp defmodule fn case with %{ <- => <> @doc if else unless cond when nil true false and or not in alias import use require defstruct @spec @moduledoc @impl {:ok, {:error, __MODULE__ Enum. Map. String. IO.inspect IO.puts raise rescue try after receive send spawn quote unquote defmacro defprotocol defimpl for"
        case .go: "func := return if else for range err nil != == && || package import var const type struct interface map[string] string int bool byte error true false go chan <- defer select switch case default break continue make( append( len( fmt.Println fmt.Errorf context.Context any float64 panic recover"
        case .html: "<div> </div> <p> </p> <a> </a> <span> </span> <button> </button> <ul> <li> </li> </ul> <br> class= id= href= src= style= <img> <input> <form> </form> <label> </label> <h1> </h1> <h2> </h2> <section> </section> <script> </script> <html> </html> <head> </head> <body> </body> <!DOCTYPE"
        case .java: "public private return if else for while class new static void String int && || == != null true false this super final import package extends implements interface abstract protected boolean double long char enum record var switch case break default continue try catch finally throw throws instanceof @Override List Map System.out.println"
        case .javascript: "const let function return if else => for while async await === !== && || console.log new this null undefined true false class extends import export from default of in typeof instanceof try catch finally throw switch case break continue do delete var void yield Promise JSON.stringify document. ?."
        case .kotlin: "fun val var return if else when for while class -> ?: ?. && || null true false this super it data object companion interface override private internal protected open abstract sealed enum import package in is as by lazy suspend try catch finally throw break continue do String Int Boolean List println listOf mapOf"
        case .markdown: "#␣ ##␣ ###␣ -␣ 1.␣ ** * ` ``` ~~ [ ]( ) >␣ -␣[␣]␣ ![ | |---| --- -␣[x]␣ <!-- --> <br> [^1] \\ <details> <summary> </summary> </details> <kbd>"
        case .php: "$this-> <?php function return if else => -> echo foreach as array public private new class extends implements interface trait use namespace static protected const null true false elseif for while switch case break default match fn try catch finally throw isset empty require_once include string int bool void === !== && || ??"
        case .python: "def return import from self if elif else for in class None True False print and or not is lambda with as while try except finally raise pass break continue yield async await len range str int list dict set __init__ __name__ global nonlocal assert del == != enumerate isinstance"
        case .ruby: "def end do if else elsif unless return nil self class module require puts => true false and or not && || == != while until for in each map case when then begin rescue ensure raise yield new initialize super attr_accessor attr_reader include extend private protected lambda proc loop break next"
        case .rust: "fn let mut return if else match -> => :: & impl struct pub use enum for in while loop self Self Some None Ok Err Result Option String &str Vec Box mod crate trait type where const static async await move ref dyn unsafe as break continue true false println! vec! format! unwrap() clone() #[derive( i32 u8 usize"
        case .sql: "SELECT FROM WHERE AND OR INSERT INTO VALUES UPDATE SET DELETE JOIN ON AS * LEFT INNER GROUP ORDER BY HAVING LIMIT OFFSET ASC DESC NULL NOT IN IS LIKE BETWEEN EXISTS DISTINCT COUNT( SUM( AVG( MIN( MAX( CASE WHEN THEN ELSE END CREATE TABLE ALTER DROP INDEX PRIMARY KEY REFERENCES RETURNING WITH UNION"
        case .swift: "let var func return if else guard for in struct self nil -> && || class enum case switch default protocol extension import private static init true false while try catch do throw throws async await some any as is where defer lazy weak override final mutating public break continue super print @State ??"
        case .typescript: "const let function return if else => type interface : string number boolean async await === !== && || ?. ?? null undefined true false any unknown void never export import from default class extends implements private public readonly as keyof typeof enum new this for of in while try catch finally throw switch case break Promise< Record< Partial< console.log"
        }
    }
}

/// Matches like editors do: the letters in order, with gaps allowed, so
/// "cnsl" finds console.log.
enum Fuzzy {
    /// Best match first; ties keep their order.
    static func search(_ query: String, in words: [String]) -> [String] {
        words.enumerated()
            .compactMap { index, word in penalty(query, word).map { ($0, index, word) } }
            .sorted { ($0.0, $0.1) < ($1.0, $1.1) }
            .map(\.2)
    }

    /// Lower is better, nil is no match. Beginning alike counts most, then
    /// how close together the letters are.
    static func penalty(_ query: String, _ word: String) -> Int? {
        let query = Array(query.lowercased()), word = Array(word.lowercased())
        // "<div>" begins with its d, unless the symbol was typed too.
        let start = query.first.map { $0.isLetter } == true ? word.firstIndex(where: \.isLetter) ?? 0 : 0
        guard let first = query.first else { return 0 }
        var best: Int?
        for from in word.indices where word[from] == first {
            var at = from, matched = 1
            while matched < query.count, let next = word[(at + 1)...].firstIndex(of: query[matched]) {
                at = next
                matched += 1
            }
            guard matched == query.count else { break }
            let gaps = at - from + 1 - query.count
            best = min(best ?? .max, (from == start ? 0 : 100) + gaps * 10)
        }
        return best
    }
}
