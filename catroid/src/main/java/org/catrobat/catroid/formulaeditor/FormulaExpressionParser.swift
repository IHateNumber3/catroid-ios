import Foundation

/// Converts the text entered by the categorized formula keyboard into the
/// FormulaElement tree used by the Catrobat interpreter.
public enum FormulaExpressionParser {
    public enum ParseError: Error { case invalidExpression }

    private enum Token: Equatable {
        case number(String), string(String), identifier(String), op(String), left, right, comma, end
    }

    private struct Parser {
        var tokens: [Token]
        var index = 0
        var current: Token { tokens[min(index, tokens.count - 1)] }
        mutating func advance() { if index < tokens.count - 1 { index += 1 } }

        private let precedence: [String: Int] = [
            "OR": 1, "LOGICAL_OR": 1, "AND": 2, "LOGICAL_AND": 2,
            "=": 3, "==": 3, "EQUAL": 3, "!=": 3, "NOT_EQUAL": 3,
            "<": 3, "SMALLER_THAN": 3, ">": 3, "GREATER_THAN": 3,
            "<=": 3, "SMALLER_OR_EQUAL": 3, ">=": 3, "GREATER_OR_EQUAL": 3,
            "+": 4, "-": 4, "*": 5, "/": 5, "%": 5, "^": 6
        ]

        mutating func expression(_ minimum: Int = 0) throws -> FormulaElement {
            var lhs = try primary()
            while case let .op(symbol) = current, let priority = precedence[symbol], priority >= minimum {
                advance()
                let rhs = try expression(priority + (symbol == "^" ? 0 : 1))
                let raw: String
                switch symbol {
                case "+": raw = Operators.plus.rawValue
                case "-": raw = Operators.minus.rawValue
                case "*": raw = Operators.mult.rawValue
                case "/": raw = Operators.divide.rawValue
                case "%": raw = Operators.mod.rawValue
                case "^": raw = Operators.pow.rawValue
                case "AND", "LOGICAL_AND": raw = Operators.logicalAnd.rawValue
                case "OR", "LOGICAL_OR": raw = Operators.logicalOr.rawValue
                case "=", "==", "EQUAL": raw = Operators.equal.rawValue
                case "!=", "NOT_EQUAL": raw = Operators.notEqual.rawValue
                case "<", "SMALLER_THAN": raw = Operators.smallerThan.rawValue
                case ">", "GREATER_THAN": raw = Operators.greaterThan.rawValue
                case "<=", "SMALLER_OR_EQUAL": raw = Operators.smallerOrEqual.rawValue
                default: raw = Operators.greaterOrEqual.rawValue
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
            case let .string(value):
                advance()
                return FormulaElement(.string, value, nil)
            case .op("NOT"), .op("LOGICAL_NOT"), .op("-"):
                let op: String
                if case let .op(value) = current { op = value } else { op = "-" }
                advance()
                let child = try primary()
                let raw = op == "-" ? Operators.minus.rawValue : Operators.logicalNot.rawValue
                return FormulaElement(.operator, raw, nil, FormulaElement(.number, "0", nil), child)
            case let .identifier(name):
                advance()
                let upperName = name.uppercased()
                if upperName == "TRUE" { return FormulaElement(.function, Functions.trueFunction.rawValue, nil) }
                if upperName == "FALSE" { return FormulaElement(.function, Functions.falseFunction.rawValue, nil) }
                if upperName == "PI" { return FormulaElement(.function, Functions.pi.rawValue, nil) }
                if upperName == "E" { return FormulaElement(.number, String(M_E), nil) }
                if let sensor = Sensors(rawValue: upperName) {
                    return FormulaElement(.sensor, sensor.rawValue, nil)
                }
                if let function = Functions(rawValue: upperName) ?? (upperName == "IF" ? Functions.ifThenElse : nil) {
                    var arguments: [FormulaElement] = []
                    if current == .left {
                        advance()
                        if current != .right {
                            arguments.append(try expression())
                            while current == .comma {
                                advance()
                                arguments.append(try expression())
                            }
                        }
                        guard current == .right else { throw ParseError.invalidExpression }
                        advance()
                    }
                    let first = arguments.first
                    let second = arguments.count > 1 ? arguments[1] : nil
                    let extra = arguments.dropFirst(2).map { Optional($0) }
                    return FormulaElement(.function, function.rawValue, nil, first, second, extra)
                }
                return FormulaElement(.userVariable, name, nil)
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
        let pattern = #""(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|[0-9]+(?:[.,][0-9]+)?|[A-Za-zА-Яа-яЁё_][A-Za-zА-Яа-яЁё0-9_]*|<=|>=|!=|==|[×÷−≤≥≠+*/%^(),<>=-]"#
        let regex = try NSRegularExpression(pattern: pattern)
        let ns = source as NSString
        let matches = regex.matches(in: source, range: NSRange(location: 0, length: ns.length))
        var tokens: [Token] = []
        var end = 0
        for match in matches {
            let gap = ns.substring(with: NSRange(location: end, length: match.range.location - end))
            guard gap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ParseError.invalidExpression }
            let value = ns.substring(with: match.range)
            if value.hasPrefix("\"") || value.hasPrefix("'") {
                let unquoted = String(value.dropFirst().dropLast())
                let decoded = unquoted
                    .replacingOccurrences(of: "\\n", with: "\n")
                    .replacingOccurrences(of: "\\t", with: "\t")
                    .replacingOccurrences(of: "\\\"", with: "\"")
                    .replacingOccurrences(of: "\\'", with: "'")
                    .replacingOccurrences(of: "\\\\", with: "\\")
                tokens.append(.string(decoded))
            } else if Double(value.replacingOccurrences(of: ",", with: ".")) != nil {
                tokens.append(.number(value.replacingOccurrences(of: ",", with: ".")))
            } else if value == "(" { tokens.append(.left) }
            else if value == ")" { tokens.append(.right) }
            else if value == "," { tokens.append(.comma) }
            else if ["+", "-", "*", "/", "%", "^", "<", ">", "<=", ">=", "=", "==", "!=", "AND", "OR", "NOT", "×", "÷", "−", "≤", "≥", "≠"].contains(value.uppercased()) {
                let normalized: [String: String] = ["×": "*", "÷": "/", "−": "-", "≤": "<=", "≥": ">=", "≠": "!="]
                tokens.append(.op(normalized[value.uppercased()] ?? value.uppercased()))
            } else { tokens.append(.identifier(value)) }
            end = match.range.location + match.range.length
        }
        guard ns.substring(from: end).trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !tokens.isEmpty else {
            throw ParseError.invalidExpression
        }
        tokens.append(.end)
        var parser = Parser(tokens: tokens)
        let root = try parser.expression()
        guard parser.current == .end else { throw ParseError.invalidExpression }
        return Formula(root)
    }
}
