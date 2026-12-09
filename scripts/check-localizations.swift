// 画面の言葉の訳の抜けを確かめる（make l10n-check が呼ぶ。Pin シリーズの決まり 16 の節）。
//
// ビルドのときにコンパイラが書き出す「訳す対象の文字の一覧」（*.stringsdata）と、翻訳表（Localizable.xcstrings）を比べて、
// 次のものを並べる。1 つでもあれば、終了コード 1 で終わる。
//   - 翻訳表にない言葉（コードに足したのに、翻訳表に入れていない）
//   - 英語の訳がない言葉
//   - コードで使わなくなった言葉（翻訳表に残っている）
//
// Xcode の画面でビルドすると、翻訳表に新しい言葉が自動で足されるが、make build（xcodebuild）では足されない。
// そのため、言葉を足したら、このスクリプトで抜けを見つけて、翻訳表に英語の訳と一緒に書き足す。
//
// 使い方: check-localizations [--info-plist <InfoPlist.xcstrings>] <*.stringsdata のあるフォルダ>… <Localizable.xcstrings>

import Foundation

var infoPlistPath: String?
var rawArgs = Array(CommandLine.arguments.dropFirst())
var positional: [String] = []
var index = 0
while index < rawArgs.count {
    if rawArgs[index] == "--info-plist" {
        guard index + 1 < rawArgs.count else {
            FileHandle.standardError.write(Data("--info-plist の後ろにパスを指定してください。\n".utf8))
            exit(2)
        }
        infoPlistPath = rawArgs[index + 1]
        index += 2
    } else {
        positional.append(rawArgs[index])
        index += 1
    }
}

guard positional.count >= 2 else {
    FileHandle.standardError.write(Data("使い方: check-localizations [--info-plist <InfoPlist.xcstrings>] <*.stringsdata のあるフォルダ>… <Localizable.xcstrings>\n".utf8))
    exit(2)
}
let catalogURL = URL(fileURLWithPath: positional.last!)
let folders = positional.dropLast().map { URL(fileURLWithPath: $0) }

/// 訳す言語（元の言語の日本語は、キーそのものなので要らない）
let targetLanguages = ["en"]

// MARK: - コードの言葉（言葉 → 使っているファイル）

var codeKeys: [String: Set<String>] = [:]
for folder in folders {
    let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    for file in files where file.pathExtension == "stringsdata" {
        guard let data = try? Data(contentsOf: file),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tables = json["tables"] as? [String: [[String: Any]]]
        else { continue }
        let source = (json["source"] as? String).map { URL(fileURLWithPath: $0).lastPathComponent } ?? file.lastPathComponent
        // 翻訳表は Localizable の 1 つだけを使う
        for entry in tables["Localizable"] ?? [] {
            guard let key = entry["key"] as? String else { continue }
            codeKeys[key, default: []].insert(source)
        }
    }
}
guard !codeKeys.isEmpty else {
    FileHandle.standardError.write(Data("訳す対象の文字の一覧（*.stringsdata）が見つかりません。先に make build を流してください。\n".utf8))
    exit(2)
}

// MARK: - 翻訳表の読み込みと検証

func loadStrings(from url: URL) -> [String: [String: Any]] {
    guard let data = try? Data(contentsOf: url),
          let catalog = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let strings = catalog["strings"] as? [String: [String: Any]]
    else {
        FileHandle.standardError.write(Data("翻訳表を読めません: \(url.path)\n".utf8))
        exit(2)
    }
    return strings
}

let strings = loadStrings(from: catalogURL)

/// 書式指定子（位置番号を除いた型マルチセット）を取り出す（"%%" は指定子から外す）
let specifierRegex = try! NSRegularExpression(pattern: #"%(\d+\$)?[+\- 0#]*(?:\d+|\*)?(?:\.(?:\d+|\*))?(?:ll|l|hh|h|z|t|j|q)?([@dDuUxXoOfeEgGcCsSpaAF])"#)

func formatSpecifiers(in text: String) -> [String] {
    let escapedStripped = text.replacingOccurrences(of: "%%", with: "")
    let nsText = escapedStripped as NSString
    let matches = specifierRegex.matches(in: escapedStripped, range: NSRange(location: 0, length: nsText.length))
    return matches.map { match in
        // 位置指定番号（例: %1$@ の "1$"）を取り除き、元の指定子部分と型を比較できるようにする
        let whole = nsText.substring(with: match.range)
        if match.range(at: 1).location != NSNotFound {
            let pos = nsText.substring(with: match.range(at: 1))
            return whole.replacingOccurrences(of: pos, with: "")
        }
        return whole
    }.sorted()
}

/// stringUnit が翻訳済みで非空か
func isValidStringUnit(_ unit: [String: Any], allowEmptyValue: Bool) -> Bool {
    guard let state = unit["state"] as? String, state == "translated",
          let value = unit["value"] as? String
    else { return false }
    return allowEmptyValue || !value.isEmpty
}

/// 指定言語の翻訳が欠けていないか・書式指定子が壊れていないかを検証する（問題内容の文字列を返す。問題なければ nil）
func validateTranslation(_ entry: [String: Any], key: String, language: String, checkSpecifiers: Bool = true) -> String? {
    guard let localizations = entry["localizations"] as? [String: Any],
          let localization = localizations[language] as? [String: Any]
    else {
        return "訳がありません"
    }
    let allowEmpty = key.isEmpty
    let expectedSpecifiers = formatSpecifiers(in: key)

    if let substitutions = localization["substitutions"] as? [String: [String: Any]], !substitutions.isEmpty {
        guard let unit = localization["stringUnit"] as? [String: Any],
              isValidStringUnit(unit, allowEmptyValue: allowEmpty)
        else { return "substitutions 元の stringUnit が未完了または空です" }
        for (subName, sub) in substitutions {
            guard let variations = sub["variations"] as? [String: Any],
                  let plural = variations["plural"] as? [String: [String: Any]], !plural.isEmpty
            else { return "substitutions(\(subName)) の plural 定義が不足しています" }
            for (form, formEntry) in plural {
                guard let formUnit = formEntry["stringUnit"] as? [String: Any],
                      isValidStringUnit(formUnit, allowEmptyValue: false)
                else { return "substitutions(\(subName).\(form)) が未完了または空です" }
            }
        }
        return nil
    }

    if let variations = localization["variations"] as? [String: Any],
       let plural = variations["plural"] as? [String: [String: Any]] {
        guard !plural.isEmpty else { return "plural の中身が空です" }
        for (form, formEntry) in plural {
            guard let formUnit = formEntry["stringUnit"] as? [String: Any],
                  isValidStringUnit(formUnit, allowEmptyValue: allowEmpty)
            else { return "plural(\(form)) が未完了または空です" }
            if checkSpecifiers, let value = formUnit["value"] as? String,
               formatSpecifiers(in: value) != expectedSpecifiers {
                return "plural(\(form)) の書式指定子が元のキーと合いません"
            }
        }
        return nil
    }

    guard let unit = localization["stringUnit"] as? [String: Any],
          isValidStringUnit(unit, allowEmptyValue: allowEmpty)
    else { return "stringUnit が未完了または空です" }

    if checkSpecifiers, let value = unit["value"] as? String,
       formatSpecifiers(in: value) != expectedSpecifiers {
        return "書式指定子が元のキーと合いません（元: \(expectedSpecifiers), 訳: \(formatSpecifiers(in: value))）"
    }
    return nil
}

// MARK: - 比べる

func describe(_ key: String) -> String {
    let sources = codeKeys[key].map { $0.sorted().joined(separator: ", ") } ?? ""
    return sources.isEmpty ? "  \(key)" : "  \(key)  （\(sources)）"
}

let notInCatalog = codeKeys.keys.filter { strings[$0] == nil }.sorted()
var translationIssues: [String: [(key: String, reason: String)]] = [:]
for language in targetLanguages {
    var issues: [(String, String)] = []
    for key in codeKeys.keys.sorted() {
        guard let entry = strings[key] else { continue }
        if let reason = validateTranslation(entry, key: key, language: language) {
            issues.append((key, reason))
        }
    }
    translationIssues[language] = issues
}
let unused = strings.keys.filter { codeKeys[$0] == nil }.sorted()

var problems = 0
if !notInCatalog.isEmpty {
    print("翻訳表にない言葉（\(notInCatalog.count) 件）:")
    notInCatalog.forEach { print(describe($0)) }
    problems += notInCatalog.count
}
for language in targetLanguages {
    let issues = translationIssues[language] ?? []
    guard !issues.isEmpty else { continue }
    print("\(language) の訳に問題がある言葉（\(issues.count) 件）:")
    issues.forEach { print("\(describe($0.key)) — \($0.reason)") }
    problems += issues.count
}
if !unused.isEmpty {
    print("コードで使わなくなった言葉（\(unused.count) 件。翻訳表から消す）:")
    unused.forEach { print("  \($0)") }
    problems += unused.count
}

if let infoPlistPath {
    let infoStrings = loadStrings(from: URL(fileURLWithPath: infoPlistPath))
    var infoIssues: [(String, String, String)] = []
    for key in infoStrings.keys.sorted() {
        let entry = infoStrings[key]!
        for language in ["ja"] + targetLanguages {
            if let reason = validateTranslation(entry, key: key, language: language, checkSpecifiers: false) {
                infoIssues.append((key, language, reason))
            }
        }
    }
    if !infoIssues.isEmpty {
        print("InfoPlist.xcstrings に問題がある言葉（\(infoIssues.count) 件）:")
        infoIssues.forEach { print("  \($0.0) [\($0.1)] — \($0.2)") }
        problems += infoIssues.count
    }
}

if problems == 0 {
    print("訳の抜け・不備はありません（\(codeKeys.count) 件）。")
} else {
    exit(1)
}
