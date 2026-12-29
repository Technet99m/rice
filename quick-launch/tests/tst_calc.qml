import QtQuick
import QtTest
import "../lib/calc.mjs" as Calc

TestCase {
    name: "Calculator"

    function test_results_data() {
        return [
            ["1+2", "3"],
            ["2 + 3 * 4", "14"],
            ["(2 + 3) * 4", "20"],
            ["0.1 + 0.2", "0.3"],
            ["10 / 4", "2.5"],
            ["10 - 4 - 3", "3"],
            ["100 / 10 / 2", "5"],
            ["6 × 7 ÷ 2", "21"],
            [".5 * 4", "2"],
            ["1e3 + 1", "1001"],
            ["-5 + 3", "-2"],
            ["2 - -3", "5"],
            ["5 * -2", "-10"],
            ["0 * -1", "0"],
            // Powers
            ["2^10", "1024"],
            ["2**3**2", "512"],
            ["-2^2", "-4"],
            ["2^-1", "0.5"],
            ["9007199254740991 - 0", "9007199254740991"],
            // Percentages and remainders
            ["20% of 150", "30"],
            ["200 + 10%", "220"],
            ["200 - 10%", "180"],
            ["10% + 5%", "0.15"],
            ["50% * 80", "40"],
            ["10 % 3", "1"],
            // Functions, constants and implicit multiplication
            ["sqrt(16)", "4"],
            ["sqrt 16 + 1", "5"],
            ["√9", "3"],
            ["max(1,200)", "200"],
            ["max((1),(200),3)", "200"],
            ["log(1000)", "3"],
            ["log(8, 2)", "3"],
            ["round(2.345, 1)", "2.3"],
            ["sin(pi)", "0"],
            ["2pi", "6.28318530718"],
            ["3(4 + 1)", "15"],
            ["5!", "120"],
            // Number formats
            ["1,200 * 2", "2400"],
            ["(1,200 + 1) * 2", "2402"],
            ["0xff", "255"],
            ["0b101 + 0o7", "12"],
            ["1/3", "0.333333333333"],
            // A leading "=" forces a calculation
            ["=42", "42"],
            ["= pi", "3.14159265359"]
        ].map(c => ({ tag: c[0], input: c[0], expected: c[1] }))
    }

    function test_results(data) {
        const result = Calc.calculate(data.input)
        verify(result !== null, "no result")
        compare(result.value, data.expected)
    }

    function test_not_a_calculation_data() {
        return [
            // App searches. Vicinae reads "t3" as a cubic tonne.
            "", " ", "t3", "t3 code", "3", "7", "7-zip", "e", "pi", "vs code", "btop++", "c++",
            "nm-connection-editor", "constructor", "=constructor", "=toString(1)",
            // Unfinished or invalid
            "=", "2 +", "(2 + 3", "2 + 3)", "2 3", "1/0", "0/0", "sqrt(-1)", "foo(2)", "sqrt()",
            "sqrt(1, 2)", "log + 1", "1,2 + 3", "1..2 + 1", "171!", "2.5!", "0xfg + 1"
        ].map(input => ({ tag: input, input: input }))
    }

    function test_not_a_calculation(data) {
        compare(Calc.calculate(data.input), null)
    }

    function test_display_groups_thousands() {
        compare(Calc.calculate("1234567 * 1").display, "1,234,567")
        compare(Calc.calculate("1234567 * -1.5").display, "-1,851,850.5")
        compare(Calc.calculate("1234567 * 1").value, "1234567")
        compare(Calc.calculate("0.1234567 * 1").display, "0.1234567")
    }
}
