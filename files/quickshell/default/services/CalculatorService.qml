pragma Singleton

import QtQuick

// Arithmetic for the launcher's calculator mode.
//
// A real tokeniser and recursive-descent parser, deliberately — *not*
// `eval()`. The query is arbitrary text from a text field, and `eval` in QML
// runs it with this file's scope: every service singleton, every property,
// `Qt.exit`. A calculator is not worth handing that to a typo, let alone to
// anything pasted in. The parser understands numbers and operators and
// nothing else, so there is no path from the input to the engine.
//
// A pure-function singleton with no state, like Thresholds.
QtObject {
    id: root

    readonly property var constants: ({
        "pi": Math.PI,
        "e": Math.E,
        "tau": Math.PI * 2
    })

    readonly property var functions: ({
        "sqrt": Math.sqrt,
        "cbrt": Math.cbrt,
        "abs": Math.abs,
        "round": Math.round,
        "floor": Math.floor,
        "ceil": Math.ceil,
        "sin": Math.sin,
        "cos": Math.cos,
        "tan": Math.tan,
        "asin": Math.asin,
        "acos": Math.acos,
        "atan": Math.atan,
        "ln": Math.log,
        "log": Math.log10,
        "log2": Math.log2,
        "exp": Math.exp,
        "sign": Math.sign
    })

    // Evaluate an expression. Returns
    //   { ok: true, value: <number>, text: <formatted> }
    // or
    //   { ok: false, error: <short reason> }
    //
    // Never throws: the caller is a result list that re-runs this on every
    // keystroke, and half-typed input is the normal case rather than an
    // error worth shouting about.
    function evaluate(expression) {
        const source = String(expression ?? "").trim();
        if (source === "")
            return { ok: false, error: "" };

        try {
            const tokens = root.tokenise(source);
            if (tokens.length === 0)
                return { ok: false, error: "" };

            const state = { tokens: tokens, at: 0 };
            const value = root.parseExpression(state, 0);

            if (state.at < tokens.length)
                return { ok: false, error: "unexpected " + tokens[state.at].value };

            if (typeof value !== "number" || !isFinite(value))
                return {
                    ok: false,
                    error: isNaN(value) ? "not a number" : "infinite"
                };

            return { ok: true, value: value, text: root.format(value) };
        } catch (error) {
            return { ok: false, error: String(error.message ?? error) };
        }
    }

    // Trailing zeros are noise and full float precision is worse: 0.1 + 0.2
    // should read 0.3, not 0.30000000000000004. Twelve significant digits is
    // past any real rounding error and short of exposing binary float dust.
    function format(value) {
        if (Number.isInteger(value) && Math.abs(value) < 1e15)
            return String(value);

        const rounded = Number(value.toPrecision(12));

        if (Math.abs(rounded) !== 0
            && (Math.abs(rounded) >= 1e15 || Math.abs(rounded) < 1e-6))
            return rounded.toExponential(6).replace(/e([+-])/, "e$1");

        return String(rounded);
    }

    // ---- tokeniser ------------------------------------------------------

    function tokenise(source) {
        const tokens = [];
        let i = 0;

        while (i < source.length) {
            const c = source[i];

            if (c === " " || c === "\t" || c === ",") {
                i++;
                continue;
            }

            // Digit separators, so a pasted "1_000_000" or "1 000" works
            if (c === "_") {
                i++;
                continue;
            }

            if (c >= "0" && c <= "9" || c === ".") {
                let j = i;
                while (j < source.length
                    && (source[j] >= "0" && source[j] <= "9"
                        || source[j] === "." || source[j] === "_"))
                    j++;

                // Exponent: 1e9, 2.5e-3
                if (j < source.length && (source[j] === "e" || source[j] === "E")) {
                    let k = j + 1;
                    if (k < source.length && (source[k] === "+" || source[k] === "-"))
                        k++;
                    if (k < source.length && source[k] >= "0" && source[k] <= "9") {
                        while (k < source.length && source[k] >= "0" && source[k] <= "9")
                            k++;
                        j = k;
                    }
                }

                const text = source.slice(i, j).replace(/_/g, "");
                const value = parseFloat(text);
                if (isNaN(value))
                    throw new Error("bad number " + text);

                tokens.push({ kind: "number", value: value });
                i = j;
                continue;
            }

            if (/[a-zA-Z]/.test(c)) {
                let j = i;
                while (j < source.length && /[a-zA-Z0-9]/.test(source[j]))
                    j++;
                tokens.push({ kind: "name", value: source.slice(i, j).toLowerCase() });
                i = j;
                continue;
            }

            if ("+-*/%^()".indexOf(c) >= 0) {
                // ** as an alias for ^
                if (c === "*" && source[i + 1] === "*") {
                    tokens.push({ kind: "op", value: "^" });
                    i += 2;
                    continue;
                }
                tokens.push({ kind: "op", value: c });
                i++;
                continue;
            }

            throw new Error("unexpected " + c);
        }

        return tokens;
    }

    // ---- parser ---------------------------------------------------------
    //
    // Precedence climbing. ^ binds tighter than * / %, which bind tighter
    // than + -, and ^ is right-associative so 2^3^2 is 512 rather than 64.

    function precedence(op) {
        if (op === "+" || op === "-")
            return 1;
        if (op === "*" || op === "/" || op === "%")
            return 2;
        if (op === "^")
            return 3;
        return -1;
    }

    function parseExpression(state, minPrecedence) {
        let left = root.parseUnary(state);

        while (state.at < state.tokens.length) {
            const token = state.tokens[state.at];
            if (token.kind !== "op")
                break;

            const level = root.precedence(token.value);
            if (level < 0 || level < minPrecedence)
                break;

            state.at++;

            const next = token.value === "^" ? level : level + 1;
            const right = root.parseExpression(state, next);

            left = root.apply(token.value, left, right);
        }

        return left;
    }

    function apply(op, left, right) {
        switch (op) {
        case "+": return left + right;
        case "-": return left - right;
        case "*": return left * right;
        case "/":
            if (right === 0)
                throw new Error("divide by zero");
            return left / right;
        case "%":
            if (right === 0)
                throw new Error("divide by zero");
            return left % right;
        case "^": return Math.pow(left, right);
        }
        throw new Error("unexpected " + op);
    }

    function parseUnary(state) {
        const token = state.tokens[state.at];
        if (token === undefined)
            throw new Error("unexpected end");

        if (token.kind === "op" && (token.value === "-" || token.value === "+")) {
            state.at++;
            const value = root.parseUnary(state);
            return token.value === "-" ? -value : value;
        }

        return root.parsePostfix(state);
    }

    // Percent as a suffix, so "50%" is 0.5 and "200 * 15%" is 30
    function parsePostfix(state) {
        let value = root.parsePrimary(state);

        while (state.at < state.tokens.length) {
            const token = state.tokens[state.at];
            if (token.kind === "op" && token.value === "%"
                && !root.startsOperand(state.tokens[state.at + 1])) {
                state.at++;
                value = value / 100;
                continue;
            }
            break;
        }

        return value;
    }

    // Whether a token could begin an operand, which is what tells the modulo
    // operator ("7 % 3") from the percent suffix ("7%")
    function startsOperand(token) {
        if (token === undefined)
            return false;
        if (token.kind === "number" || token.kind === "name")
            return true;
        return token.kind === "op"
            && (token.value === "(" || token.value === "-" || token.value === "+");
    }

    function parsePrimary(state) {
        const token = state.tokens[state.at];
        if (token === undefined)
            throw new Error("unexpected end");

        if (token.kind === "number") {
            state.at++;
            return token.value;
        }

        if (token.kind === "name") {
            state.at++;

            if (root.constants[token.value] !== undefined)
                return root.constants[token.value];

            const fn = root.functions[token.value];
            if (fn === undefined)
                throw new Error("unknown " + token.value);

            const next = state.tokens[state.at];
            if (next === undefined || next.kind !== "op" || next.value !== "(")
                throw new Error(token.value + " needs ()");

            state.at++;
            const argument = root.parseExpression(state, 0);

            const close = state.tokens[state.at];
            if (close === undefined || close.kind !== "op" || close.value !== ")")
                throw new Error("missing )");
            state.at++;

            return fn(argument);
        }

        if (token.kind === "op" && token.value === "(") {
            state.at++;
            const value = root.parseExpression(state, 0);

            const close = state.tokens[state.at];
            if (close === undefined || close.kind !== "op" || close.value !== ")")
                throw new Error("missing )");
            state.at++;

            return value;
        }

        throw new Error("unexpected " + token.value);
    }
}
