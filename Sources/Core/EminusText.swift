import Foundation

enum EminusText {
    static func links(in html: String) -> [URL] {
        let pattern = try! NSRegularExpression(pattern: "(?i)(?:href|src)\\s*=\\s*[\"'](https://[^\"']+)[\"']")
        let source = html as NSString
        var seen: Set<String> = []
        return pattern.matches(in: html, range: NSRange(location: 0, length: source.length)).compactMap { match in
            let text = source.substring(with: match.range(at: 1)).replacingOccurrences(of: "&amp;", with: "&")
            guard let url = URL(string: text), url.scheme == "https", url.host != nil, seen.insert(text).inserted else { return nil }
            return url
        }
    }
    // El texto HTML de la API se convierte a texto nativo, sin ejecutar scripts.
    static func plain(_ html: String) -> String {
        var result = html.replacingOccurrences(of: "(?is)<(script|style)\\b[^>]*>.*?</\\1>", with: "", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?i)<br\\s*/?>|</(?:p|div|li|h[1-6]|tr)>", with: "\n", options: .regularExpression)
        result = result.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        return decodeEntities(result).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func decodeEntities(_ result: String) -> String {
        guard result.contains("&") else { return result }
        let entities = ["nbsp": " ", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "amp": "&",
                        "aacute": "á", "eacute": "é", "iacute": "í", "oacute": "ó", "uacute": "ú", "ntilde": "ñ", "uuml": "ü",
                        "Aacute": "Á", "Eacute": "É", "Iacute": "Í", "Oacute": "Ó", "Uacute": "Ú", "Ntilde": "Ñ", "Uuml": "Ü",
                        "iexcl": "¡", "iquest": "¿", "copy": "©", "reg": "®", "deg": "°", "ordm": "º", "ordf": "ª",
                        "ndash": "–", "mdash": "—", "hellip": "…", "bull": "•", "ldquo": "\"", "rdquo": "\"", "lsquo": "'", "rsquo": "'",
                        "laquo": "«", "raquo": "»", "middot": "·", "times": "×", "euro": "€", "acute": "´", "ccedil": "ç", "Ccedil": "Ç",
                        "agrave": "à", "egrave": "è", "ograve": "ò", "auml": "ä", "ouml": "ö", "sup2": "²", "frac12": "½", "rarr": "→", "larr": "←"]
        let pattern = try! NSRegularExpression(pattern: "&(#(?:[xX][0-9a-fA-F]+|[0-9]+)|[A-Za-z]+);")
        let source = result as NSString
        let decoded = NSMutableString(string: result)
        for match in pattern.matches(in: result, range: NSRange(location: 0, length: source.length)).reversed() {
            let key = source.substring(with: match.range(at: 1))
            var value = entities[key]
            if key.hasPrefix("#") {
                let hexadecimal = key.lowercased().hasPrefix("#x")
                let digits = key.dropFirst(hexadecimal ? 2 : 1)
                if let code = UInt32(digits, radix: hexadecimal ? 16 : 10), let scalar = UnicodeScalar(code) {
                    value = String(scalar)
                }
            }
            if let value { decoded.replaceCharacters(in: match.range, with: value) }
        }
        return decoded as String
    }
}
