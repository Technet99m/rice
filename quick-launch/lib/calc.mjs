// Calculator: a small recursive descent parser, so typed text is never eval'd.

const CONSTANTS = { pi: Math.PI, "π": Math.PI, tau: 2 * Math.PI, e: Math.E }

const log = (x, base) => base === undefined ? Math.log10(x) : Math.log(x) / Math.log(base)

const round = (x, digits) => {
    const scale = Math.pow(10, digits || 0)
    return Math.round(x * scale) / scale
}

// Pi is not exact in binary, so drop the noise that makes sin(pi) 1.2e-16
const trig = fn => x => Number(fn(x).toFixed(15))

// name: [function, min arguments, max arguments]
const FUNCTIONS = {
    sqrt: [Math.sqrt, 1, 1],
    cbrt: [Math.cbrt, 1, 1],
    abs: [Math.abs, 1, 1],
    exp: [Math.exp, 1, 1],
    ln: [Math.log, 1, 1],
    log: [log, 1, 2],
    log2: [Math.log2, 1, 1],
    sin: [trig(Math.sin), 1, 1],
    cos: [trig(Math.cos), 1, 1],
    tan: [trig(Math.tan), 1, 1],
    asin: [Math.asin, 1, 1],
    acos: [Math.acos, 1, 1],
    atan: [Math.atan, 1, 1],
    deg: [x => x * 180 / Math.PI, 1, 1],
    rad: [x => x * Math.PI / 180, 1, 1],
    floor: [Math.floor, 1, 1],
    ceil: [Math.ceil, 1, 1],
    round: [round, 1, 2],
    min: [Math.min, 1, Infinity],
    max: [Math.max, 1, Infinity]
}

const has = (object, key) => Object.prototype.hasOwnProperty.call(object, key)

const RADIX = /^(?:0x[0-9a-f]+|0b[01]+|0o[0-7]+)(?![0-9a-z_.])/
const GROUPED = /^\d{1,3}(?:,\d{3})+(?![\d,])(?:\.\d+)?/
const DECIMAL = /^(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?/
const NAME = /^[a-zπ][a-z0-9]*/
const OPERATOR = /^(?:\*\*|[-+*/^%!(),])/

function tokenize(text) {
    let rest = text.toLowerCase()
        .replace(/[×·]/g, "*").replace(/÷/g, "/").replace(/[−–]/g, "-").replace(/√/g, " sqrt ")
        .trim()
    const tokens = []
    // One entry per open parenthesis: whether it belongs to a function call. Commas
    // separate arguments there, so max(1,200) is two numbers but 1,200 is one.
    const calls = []

    while (rest !== "") {
        const inCall = calls.indexOf(true) !== -1
        let match
        if ((match = RADIX.exec(rest))) {
            tokens.push({ type: "number", value: Number(match[0]), radix: true })
        } else if ((match = !inCall && GROUPED.exec(rest))) {
            tokens.push({ type: "number", value: Number(match[0].replace(/,/g, "")) })
        } else if ((match = DECIMAL.exec(rest))) {
            tokens.push({ type: "number", value: Number(match[0]) })
        } else if ((match = NAME.exec(rest))) {
            tokens.push({ type: "name", value: match[0] })
        } else if ((match = OPERATOR.exec(rest))) {
            const op = match[0] === "**" ? "^" : match[0]
            const previous = tokens[tokens.length - 1]
            if (op === "(") calls.push(previous !== undefined && has(FUNCTIONS, previous.value))
            else if (op === ")") calls.pop()
            tokens.push({ type: "op", value: op })
        } else {
            return null
        }
        rest = rest.slice(match[0].length).trim()
    }
    return tokens
}

// Whether text typed without a leading "=" is meant as a calculation
function looksLikeCalculation(tokens) {
    if (tokens.length === 1) return tokens[0].radix === true
    return tokens.some(t => t.type !== "name")
}

function factorial(n) {
    if (n < 0 || n % 1 !== 0 || n > 170) throw new Error("factorial out of range")
    let result = 1
    for (let i = 2; i <= n; i++) result *= i
    return result
}

function Parser(tokens) {
    let pos = 0

    const isOp = (value, offset) => {
        const token = tokens[pos + (offset || 0)]
        return token !== undefined && token.type === "op" && token.value === value
    }
    const accept = value => isOp(value) && ++pos > 0
    const expect = value => { if (!accept(value)) throw new Error("expected " + value) }
    const startsOperand = offset => {
        const token = tokens[pos + (offset || 0)]
        return token !== undefined && (token.type !== "op" || token.value === "(")
    }
    const isOf = offset => {
        const token = tokens[pos + (offset || 0)]
        return token !== undefined && token.type === "name" && token.value === "of"
    }
    // "10 % 3" is a remainder, "10%" and "10% + 1" are percentages
    const atPercent = () => isOp("%") && !(startsOperand(1) && !isOf(1))

    // Values carry a percent flag so that 200 + 10% can mean 220
    const plain = value => ({ value: value, percent: false })

    function sum() {
        let left = product()
        while (isOp("+") || isOp("-")) {
            const sign = tokens[pos++].value === "+" ? 1 : -1
            const right = product()
            const amount = right.percent && !left.percent ? left.value * right.value : right.value
            left = { value: left.value + sign * amount, percent: left.percent && right.percent }
        }
        return left
    }

    function product() {
        let left = unary()
        for (;;) {
            if (accept("*")) left = plain(left.value * unary().value)
            else if (accept("/")) left = plain(left.value / unary().value)
            else if (accept("%")) left = plain(left.value % unary().value)
            else if (isOf()) { pos++; left = plain(left.value * unary().value) }
            // Implicit multiplication: 2pi, 3(4 + 1)
            else if (startsOperand() && tokens[pos].type !== "number") left = plain(left.value * power().value)
            else return left
        }
    }

    function unary() {
        if (accept("+")) return unary()
        if (accept("-")) {
            const operand = unary()
            return { value: -operand.value, percent: operand.percent }
        }
        return power()
    }

    function power() {
        const base = postfix()
        // Right-associative, and binds tighter than a leading minus: -2^2 = -4
        return accept("^") ? plain(Math.pow(base.value, unary().value)) : base
    }

    function postfix() {
        let result = plain(operand())
        for (;;) {
            if (accept("!")) result = plain(factorial(result.value))
            else if (atPercent()) { pos++; result = { value: result.value / 100, percent: true } }
            else return result
        }
    }

    function operand() {
        const token = tokens[pos++]
        if (token === undefined) throw new Error("unexpected end")
        if (token.type === "number") return token.value
        if (token.type === "op") {
            if (token.value !== "(") throw new Error("unexpected " + token.value)
            const inner = sum().value
            expect(")")
            return inner
        }
        if (has(CONSTANTS, token.value)) return CONSTANTS[token.value]
        if (!has(FUNCTIONS, token.value)) throw new Error("unknown name " + token.value)
        return call(FUNCTIONS[token.value])
    }

    function call(definition) {
        if (!accept("(")) {
            // "sqrt 16" works for functions of one argument
            if (definition[1] !== 1) throw new Error("expected (")
            return definition[0](postfix().value)
        }
        const args = [sum().value]
        while (accept(",")) args.push(sum().value)
        expect(")")
        if (args.length < definition[1] || args.length > definition[2]) throw new Error("wrong argument count")
        return definition[0].apply(null, args)
    }

    this.run = () => {
        const result = sum().value
        if (pos !== tokens.length) throw new Error("trailing input")
        return result
    }
}

function format(value) {
    // 12 digits hides binary rounding noise such as 0.1 + 0.2; integers stay exact
    const rounded = Number.isSafeInteger(value) ? value : Number(value.toPrecision(12))
    const plain = String(rounded === 0 ? 0 : rounded)
    if (plain.indexOf("e") !== -1) return { value: plain, display: plain }
    const parts = plain.split(".")
    const whole = parts[0].replace(/\B(?=(\d{3})+(?!\d))/g, ",")
    return { value: plain, display: parts.length > 1 ? whole + "." + parts[1] : whole }
}

// Returns { value: text to copy, display: text to show }, or null if the text is
// not a calculation. A leading "=" forces a calculation; otherwise there has to be
// something to calculate, so that app searches such as "t3" or "7" stay searches.
export function calculate(text) {
    const trimmed = text.trim()
    const forced = trimmed[0] === "="
    const tokens = tokenize(forced ? trimmed.slice(1) : trimmed)
    if (!tokens || (!forced && !looksLikeCalculation(tokens))) return null
    try {
        const result = new Parser(tokens).run()
        return typeof result === "number" && isFinite(result) ? format(result) : null
    } catch (error) {
        return null
    }
}
