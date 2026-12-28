import Foundation

/// Converts the text entered by the categorized formula keyboard into the
/// FormulaElement tree used by the Catrobat interpreter.
public enum FormulaExpressionParser {
    public enum ParseError: Error { case invalidExpression }

    private enum Token: Equatable {
        case number(String), string(String), identifier(String), quotedIdentifier(String), op(String), left, right, comma, end
    }

    private struct Parser {
        var tokens: [Token]
        var index = 0
        var current: Token { tokens[min(index, tokens.count - 1)] }
        mutating func advance() { if index < tokens.count - 1 { index += 1 } }

        // Keep these levels aligned with Operators.priority in the
        // interpreter: equality, relational comparisons, arithmetic, then power.
        private let precedence: [String: Int] = [
            "OR": 1, "LOGICAL_OR": 1, "AND": 2, "LOGICAL_AND": 2,
            "=": 3, "==": 3, "EQUAL": 3, "!=": 4, "NOT_EQUAL": 4,
            "<": 4, "SMALLER_THAN": 4, ">": 4, "GREATER_THAN": 4,
            "<=": 4, "SMALLER_OR_EQUAL": 4, ">=": 4, "GREATER_OR_EQUAL": 4,
            "+": 5, "PLUS": 5, "-": 5, "MINUS": 5,
            "*": 6, "MULT": 6, "/": 6, "DIVIDE": 6, "%": 6, "MOD": 6,
            "^": 7, "POW": 7
        ]

        mutating func expression(_ minimum: Int = 0) throws -> FormulaElement {
            var lhs = try primary()
            while case let .op(symbol) = current, let priority = precedence[symbol], priority >= minimum {
                advance()
                let rhs = try expression(priority + 1)
                // Infix MOD/% is an Operators.MOD node in Android. The
                // separate MOD(a, b) function is parsed in primary() as a function.
                let raw: String
                switch symbol {
                case "+", "PLUS": raw = Operators.plus.rawValue
                case "-", "MINUS": raw = Operators.minus.rawValue
                case "*", "MULT": raw = Operators.mult.rawValue
                case "/", "DIVIDE": raw = Operators.divide.rawValue
                case "%", "MOD": raw = Operators.mod.rawValue
                case "^", "POW": raw = Operators.pow.rawValue
                case "AND", "LOGICAL_AND": raw = Operators.logicalAnd.rawValue
                case "OR", "LOGICAL_OR": raw = Operators.logicalOr.rawValue
                case "=", "==", "EQUAL": raw = Operators.equal.rawValue
                case "!=", "NOT_EQUAL": raw = Operators.notEqual.rawValue
                case "<", "SMALLER_THAN": raw = Operators.smallerThan.rawValue
                case ">", "GREATER_THAN": raw = Operators.greaterThan.rawValue
                case "<=", "SMALLER_OR_EQUAL": raw = Operators.smallerOrEqual.rawValue
                case ">=", "GREATER_OR_EQUAL": raw = Operators.greaterOrEqual.rawValue
                default: throw ParseError.invalidExpression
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
                if op == "-" {
                    // Android's term() consumes exactly one term after unary minus.
                    let child = try primary()
                    return FormulaElement(.operator, Operators.minus.rawValue, nil, nil, child)
                }
                // Android's term() consumes one term after NOT; equal-priority
                // comparisons are attached outside the unary NOT node.
                let child = try primary()
                return FormulaElement(.operator, Operators.logicalNot.rawValue, nil, nil, child)
            case let .quotedIdentifier(name):
                advance()
                return FormulaElement(.userVariable, name, nil)
            case let .identifier(name):
                advance()
                // Catrobat variable names may contain spaces (for example, "мой ответ").
                // Consecutive identifier tokens form one variable name until an operator,
                // comma, or parenthesis separates the next formula element.
                var resolvedName = name
                while case let .identifier(nextName) = current {
                    resolvedName += " " + nextName
                    advance()
                }
                let upperName = resolvedName.uppercased()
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
                return FormulaElement(.userVariable, resolvedName, nil)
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

    /// Converts a FormulaElement tree back to editable expression text.
    /// Reading only root.getValue() loses operands: Android stores unary minus
    /// as a MINUS operator node with a nil leftChild and the operand in rightChild.
    public static func string(from element: FormulaElement?) -> String {
        guard let element else { return "0" }
        let value = element.rawValue ?? element.getValue()
        func renderDataIdentifier(_ name: String) -> String {
            let upper = name.uppercased()
            let reserved: Set<String> = [
                "TRUE", "FALSE", "PI", "E", "AND", "OR", "NOT",
                "LOGICAL_AND", "LOGICAL_OR", "LOGICAL_NOT",
                "EQUAL", "NOT_EQUAL", "SMALLER_THAN", "GREATER_THAN",
                "SMALLER_OR_EQUAL", "GREATER_OR_EQUAL",
                "PLUS", "MINUS", "MULT", "DIVIDE", "MOD", "POW"
            ]
            let isPlainIdentifier = name.range(
                of: #"^[A-Za-zА-Яа-яЁё_][A-Za-zА-Яа-яЁё0-9_]*$"#,
                options: .regularExpression
            ) != nil
            if isPlainIdentifier && !reserved.contains(upper)
                && Functions(rawValue: upper) == nil && Sensors(rawValue: upper) == nil {
                return name
            }
            let escaped = name
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "`", with: "\\`")
            return "`" + escaped + "`"
        }
        switch element.elementType {
        case .number:
            return value
        case .string:
            let escaped = value
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
                .replacingOccurrences(of: "\r", with: "\\r")
                .replacingOccurrences(of: "\n", with: "\\n")
                .replacingOccurrences(of: "\t", with: "\\t")
            return "\"\(escaped)\""
        case .operator:
            guard let op = Operators(rawValue: value) else { return value }
            let left = element.leftChild
            let right = element.rightChild
            if op == .logicalNot { return "NOT \(string(from: right))" }
            if op == .minus, left == nil || (left?.elementType == .number && left?.rawValue == "0") {
                return "-\(string(from: right))"
            }
            let symbol: String
            switch op {
            case .plus: symbol = "+"
            case .minus: symbol = "-"
            case .mult: symbol = "*"
            case .divide: symbol = "/"
            case .mod: symbol = "%"
            case .pow: symbol = "^"
            case .logicalAnd: symbol = "AND"
            case .logicalOr: symbol = "OR"
            case .equal: symbol = "=="
            case .notEqual: symbol = "!="
            case .smallerThan: symbol = "<"
            case .greaterThan: symbol = ">"
            case .smallerOrEqual: symbol = "<="
            case .greaterOrEqual: symbol = ">="
            case .logicalNot: symbol = "NOT"
            }
            func operand(_ child: FormulaElement?) -> String {
                guard let child else { return "0" }
                let rendered = string(from: child)
                return child.elementType == .operator ? "(" + rendered + ")" : rendered
            }
            return operand(left) + " " + symbol + " " + operand(right)
        case .function:
            if value == Functions.trueFunction.rawValue { return "TRUE" }
            if value == Functions.falseFunction.rawValue { return "FALSE" }
            if value == Functions.pi.rawValue { return "PI" }
            let arguments = ([element.leftChild, element.rightChild] + element.additionalChildren)
                .compactMap { $0 }.map { string(from: $0) }
            return arguments.isEmpty ? value : "\(value)(\(arguments.joined(separator: ", ")))"
        case .sensor, .collisionFormula:
            return value
        case .userDefinedBrickInput:
            return renderDataIdentifier(value)
        case .userList, .userVariable:
            return renderDataIdentifier(value)
        case .bracket:
            let nested = element.additionalChildren.last ?? element.rightChild
            return "(\(string(from: nested)))"
        }
    }

    public static func parse(_ source: String,
                             userListNames: Set<String> = [],
                             userDefinedBrickInputNames: Set<String> = []) throws -> Formula {
        let pattern = #"`(?:\\.|[^`\\])*`|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|(?:[0-9]+(?:\\.[0-9]*)?|\\.[0-9]+)(?:[eE][+-]?[0-9]+)?|[A-Za-zА-Яа-яЁё_][A-Za-zА-Яа-яЁё0-9_]*|<=|>=|!=|==|[×÷−≤≥≠+*/%^(),<>=-]"#
        let regex = try NSRegularExpression(pattern: pattern)
        let ns = source as NSString
        let matches = regex.matches(in: source, range: NSRange(location: 0, length: ns.length))
        // Keep the parser's recursion bounded like Android's MAXIMUM_TOKENS_TO_PARSE.
        guard matches.count <= 1000 else { throw ParseError.invalidExpression }
        var tokens: [Token] = []
        var end = 0
        for match in matches {
            let gap = ns.substring(with: NSRange(location: end, length: match.range.location - end))
            guard gap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ParseError.invalidExpression }
            let value = ns.substring(with: match.range)
            if value.hasPrefix("`") {
                let unquoted = String(value.dropFirst().dropLast())
                let decoded = unquoted
                    .replacingOccurrences(of: "\\\`", with: "`")
                    .replacingOccurrences(of: "\\\\", with: "\\")
                tokens.append(.quotedIdentifier(decoded))
            } else if value.hasPrefix("\"") || value.hasPrefix("'") {
                let unquoted = String(value.dropFirst().dropLast())
                let decoded = unquoted
                    .replacingOccurrences(of: "\\r", with: "\r")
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
            else if ["+", "-", "*", "/", "%", "^", "<", ">", "<=", ">=", "=", "==", "!=", "AND", "OR", "NOT", "LOGICAL_AND", "LOGICAL_OR", "LOGICAL_NOT", "EQUAL", "NOT_EQUAL", "SMALLER_THAN", "GREATER_THAN", "SMALLER_OR_EQUAL", "GREATER_OR_EQUAL", "PLUS", "MINUS", "MULT", "DIVIDE", "MOD", "POW", "×", "÷", "−", "≤", "≥", "≠"].contains(value.uppercased()) {
                let normalized: [String: String] = ["×": "*", "÷": "/", "−": "-", "≤": "<=", "≥": ">=", "≠": "!="]
                let followingText = ns.substring(from: match.range.location + match.range.length)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                // MOD is both an infix operator and a two-argument Catrobat
                // function. A following "(" means a function only where a new
                // operand is expected; "5 MOD (2 + 1)" is still infix MOD.
                let previousExpectsOperand: Bool
                if let previous = tokens.last {
                    switch previous {
                    case .op(_), .left, .comma:
                        previousExpectsOperand = true
                    default:
                        previousExpectsOperand = false
                    }
                } else {
                    previousExpectsOperand = true
                }
                if value.uppercased() == "MOD" && followingText.hasPrefix("(")
                    && previousExpectsOperand {
                    tokens.append(.identifier(value))
                } else {
                    tokens.append(.op(normalized[value.uppercased()] ?? value.uppercased()))
                }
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
        func resolveContextIdentifiers(_ element: FormulaElement) {
            if element.elementType == .userVariable, let name = element.rawValue {
                if userDefinedBrickInputNames.contains(name) {
                    element.replaceElement(.userDefinedBrickInput, name)
                } else if userListNames.contains(name) {
                    element.replaceElement(.userList, name)
                }
            }
            if let left = element.leftChild { resolveContextIdentifiers(left) }
            if let right = element.rightChild { resolveContextIdentifiers(right) }
            element.additionalChildren.compactMap { $0 }.forEach(resolveContextIdentifiers)
        }
        resolveContextIdentifiers(root)
        return Formula(root)
    }
}
