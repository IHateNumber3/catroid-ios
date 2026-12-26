import Foundation

/// Parses the arithmetic subset used by the native formula editor.
/// The resulting tree is the same FormulaElement tree consumed by runtime evaluation.
public enum FormulaExpressionParser {
    public enum ParseError: Error { case invalidExpression, unexpectedToken(String) }

    private enum Token: Equatable {
        case number(String), identifier(String), op(String), left, right, end
    }

    private struct Parser {
        var tokens: [Token]
        var index = 0
        var current: Token { tokens[min(index, tokens.count - 1)] }
        mutating func advance() { if index < tokens.count - 1 { index += 1 } }

        mutating func expression(_ minimum: Int = 0) throws -> FormulaElement {
            var lhs = try primary()
            let priorities = ["+": 1, "-": 1, "*": 2, "/": 2, "%": 2, "^": 3]
            while case let .op(symbol) = current, let priority = priorities[symbol], priority >= minimum {
                advance()
                let rhs = try expression(priority + (symbol == "^" ? 0 : 1))
                let raw: String
                switch symbol {
                case "+": raw = Operators.plus.rawValue
                case "-": raw = Operators.minus.rawValue
                case "*": raw = Operators.mult.rawValue
                case "/": raw = Operators.divide.rawValue
                case "%": raw = Operators.mod.rawValue
                default: raw = Operators.pow.rawValue
                }
                lhs = FormulaElement(.operator, raw, nil, lhs, rhs)
            }
            return lhs
        }

        mutating func primary() throws -> FormulaElement {
            switch current {
            case let .number(value):
                advance()
                return FormulaElement(.number, value, nil)
            case let .identifier(name):
                advance()
                return FormulaElement(.userVariable, name, nil)
            case .op("-"):
                advance()
                let child = try primary()
                return FormulaElement(.operator, Operators.minus.rawValue, nil,
                                      FormulaElement(.number, "0", nil), child)
            case .left:
                advance()
                let nested = try expression()
                guard current == .right else { throw ParseError.invalidExpression }
                advance()
                return FormulaElement(.bracket, "BRACKET", nil, nil, nested)
            default:
                throw ParseError.invalidExpression
            }
        }
    }

    public static func parse(_ source: String) throws -> Formula {
        let pattern = #"[0-9]+(?:[.,][0-9]+)?|[A-Za-zА-Яа-яЁё_][A-Za-zА-Яа-яЁё0-9_]*|[+*/%^()-]"#
        let regex = try NSRegularExpression(pattern: pattern)
        let ns = source as NSString
        let matches = regex.matches(in: source, range: NSRange(location: 0, length: ns.length))
        var tokens: [Token] = []
        var end = 0
        for match in matches {
            let gap = ns.substring(with: NSRange(location: end, length: match.range.location - end))
            guard gap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ParseError.invalidExpression }
            let value = ns.substring(with: match.range)
            if Double(value.replacingOccurrences(of: ",", with: ".")) != nil { tokens.append(.number(value.replacingOccurrences(of: ",", with: "."))) }
            else if value == "(" { tokens.append(.left) }
            else if value == ")" { tokens.append(.right) }
            else if ["+", "-", "*", "/", "%", "^"].contains(value) { tokens.append(.op(value)) }
            else { tokens.append(.identifier(value)) }
            end = match.range.location + match.range.length
        }
        guard ns.substring(from: end).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !tokens.isEmpty else { throw ParseError.invalidExpression }
        tokens.append(.end)
        var parser = Parser(tokens: tokens)
        let root = try parser.expression()
        guard parser.current == .end else { throw ParseError.invalidExpression }
        return Formula(root)
    }
}
