@testset "German formatting" begin
    @test de_number(1234.56; digits = 1) == "1.234,6"
    @test de_number(1234.4; digits = 0) == "1.234"
    @test de_number(-1234.5; digits = 1) == "−1.234,5"
    # string(::Float64) switches to 1.0e6 notation from a million and below 1e-4
    @test de_number(15_548_280; digits = 1) == "15.548.280,0"
    @test de_number(2.3e9; digits = 1) == "2.300.000.000,0"
    @test de_number(-2.3e9; digits = 2) == "−2.300.000.000,00"
    @test de_number(999_999.95; digits = 1) == "1.000.000,0"
    @test de_number(1e-5; digits = 6) == "0,000010"
    @test de_number(-0.04; digits = 1) == "0,0"
    @test de_number(missing) == "–"
    # A half rounds away from zero, as HTMXObjects writes the same number in a table.
    @test de_int(2.5) == "3" && de_int(-2.5) == "−3" && de_int(12.5) == "13"
    @test de_number(0.25; digits = 1) == "0,3" && de_number(25; digits = -1) == "30"
    @test de_percent(0.125) == "13 %"
    @test de_compact(76_500) == "77\u00a0Tsd."
    for x in (0.5, 1.5, 2.5, -2.5, 12.5, 0.125, 0.25, 1.45, 2.675, 1234.5, -0.04), digits in 0:3
        @test de_number(x; digits) == format_number(x; texts = table_texts(:de), digits)
    end
    @test de_number(nothing) == "–"
    @test de_int(1859) == "1.859"
    @test de_percent(0.5476; digits = 1) == "54,8 %"
    @test de_percent(missing) == "–"
    # A share's decimal point moves; 100 * 0.145 is 14.499999999999998.
    @test de_percent(0.145) == "15 %" && de_signed_percent(0.145) == "+15 %" && de_signed_percent(-0.145) == "−15 %"
    @test all(i -> de_percent(i / 1000) == "$((i + 5) ÷ 10) %", 0:999)
    @test all(i -> de_percent(i / 10000; digits = 1) == replace("$((i + 5) ÷ 10 / 10) %", '.' => ','), 0:9999)
    @test RegionExplorer._percent(0.145, :en) == "15%" && RegionExplorer._percent(0.145, :de) == "15 %"
    @test RegionExplorer._level_text.((0.95, 0.998, 0.9), :de) == ("95", "99,8", "90")
    @test RegionExplorer._level_text.((0.95, 0.998, 0.9), :en) == ("95", "99.8", "90")
    @test de_signed_percent(0.05) == "+5 %"
    @test de_signed_percent(-0.05) == "−5 %"
    @test missingish(missing) && missingish(nothing) && missingish(NaN)
    @test !missingish(0.0)
    # An optional text: the same dash as a missing number when there is none.
    @test de_text(missing) == de_text(nothing) == de_text(NaN) == de_number(missing) == "–"
    @test de_text("") == de_text("  \n\t") == "–"
    @test de_text("Universität Bonn") == "Universität Bonn"
    @test de_text(" Bonn ") == " Bonn "          # text is shown as given, not trimmed
    @test de_text(SubString("Bonn, Köln", 1, 4)) isa String
    @test de_text(SubString("Bonn, Köln", 1, 4)) == "Bonn"
    @test de_text(""; empty = "keine Angabe") == "keine Angabe"
    @test de_text(missing; empty = "") == ""
    @test de_text(join(String[], ", ")) == "–"  # an empty list joined
    # A number or a date is not text: string(1.5e6) would write "1.5e6".
    @test_throws ArgumentError de_text(1.5e6)
    @test_throws ArgumentError de_text(42)
    @test_throws ArgumentError de_text(:bonn)
end

@testset "Decimal scaling boundaries" begin
    # These scaled products are exactly representable in Float64. The helper
    # retains Float64 rounding, rather than promising arbitrary precision.
    for d in (18, 19, 20, 21)
        @test de_number(1.25; digits = d) == "1,25" * "0"^(d - 2)
        @test de_number(-1.25; digits = d) == "−1,25" * "0"^(d - 2)
    end
    @test de_number(1e-20; digits = 21) == "0," * "0"^19 * "10"
    @test de_number(0.0; digits = 38) == "0," * "0"^38
    @test de_number(1e-38; digits = 38) == "0," * "0"^37 * "1"
    @test de_number(1234.5; digits = -2) == "1.200"
    @test de_number(-0.04; digits = 1) == "0,0"
    # The existing formatter stores the scaled count in Int128. Neither its
    # scale nor that count may wrap; this does not add arbitrary precision.
    for d in (39, 64)
        @test_throws OverflowError de_number(1.25; digits = d)
        @test_throws OverflowError de_number(0.0; digits = d)
    end
    @test_throws InexactError de_number(1e39; digits = 0)
    @test_throws InexactError de_number(2.0; digits = 38)
    for value in (missing, nothing, NaN, Inf)
        @test de_number(value; digits = 64) == "–"
    end
end

@testset "Compact German numbers" begin
    # two significant digits, never cutting the unit's whole part; whole numbers below 10.000
    @test de_compact(76_200) == "76\u00a0Tsd."
    @test de_compact(263_456) == "263\u00a0Tsd."
    @test de_compact(12_345) == "12\u00a0Tsd."
    @test de_compact(1_682_946) == "1,7\u00a0Mio."
    @test de_compact(2.3e9) == "2,3\u00a0Mrd."
    @test de_compact(1.5e12) == "1,5\u00a0Bio."
    @test de_compact(999.7e9) == "1,0\u00a0Bio."
    @test de_compact(9_870) == "9.870"
    @test de_compact(5) == "5"
    @test de_compact(0) == "0"
    @test de_compact(-76_200) == "−76\u00a0Tsd."
    @test de_compact(missing) == "–"
    @test de_compact(NaN) == "–"
    # rounding that reaches the next unit, or the threshold, writes that unit
    @test de_compact(999_700) == "1,0\u00a0Mio."
    @test de_compact(999_400) == "999\u00a0Tsd."
    @test de_compact(9_999.6) == "10\u00a0Tsd."
    @test de_compact(1_682_946; sigdigits = 3) == "1,68\u00a0Mio."
    @test de_compact(1_500; from = 1_000) == "1,5\u00a0Tsd."
    @test de_compact(12_345; sigdigits = 9) == "12,345\u00a0Tsd."   # never finer than whole units
    @test_throws ArgumentError de_compact(76_200; sigdigits = 0)
    # The unit words, after a no-break space, and the threshold are HTMXObjects'
    # German table texts: where the rounding is the same, a table's compact
    # number and de_compact read alike.
    @test RegionExplorer._DE_TABLE_TEXTS.compact_from == table_texts(:de).compact_from == 10_000
    for x in (76_200, 263_456, 12_345, 1_682_946, 2.3e9, 2.3e12, -76_200, 999_700, 9_870)
        @test (x, de_compact(x)) == (x, format_number(x; compact = true, texts = table_texts(:de)))
    end
    # an uncertainty's decade sets the last digit
    @test de_compact(76_200; sd = 11_000) == "80\u00a0Tsd."
    @test de_compact(76_200; sd = 3_000) == "76\u00a0Tsd."
    @test de_compact(1_682_946; sd = 30_000) == "1,68\u00a0Mio."
    @test de_compact(9_000; sd = 11_000) == "10\u00a0Tsd."
    @test de_compact(76_200; sd = missing) == "76\u00a0Tsd."
    # intervals: the unit once, both bounds rounded at the same place, without an
    # sd at the decade of the sd a 95 % interval of that width has
    @test de_compact_interval(60_100, 103_000) == "60–100\u00a0Tsd."
    @test de_compact_interval(20_100, 36_700) == "20–37\u00a0Tsd."
    @test de_compact_interval(900_000, 1_200_000) == "0,90–1,20\u00a0Mio."
    @test de_compact_interval(9_000, 12_000) == "9,0–12,0\u00a0Tsd."
    @test de_compact_interval(850, 1_200) == "850–1.200"
    @test de_compact_interval(60_100, 103_000; sd = 11_000) == "60–100\u00a0Tsd."
    @test de_compact_interval(missing, 5) == "–"
    # a narrow interval keeps its width (snag writing-an-estim-a1af4244: was "1,4–1,4 Mio.")
    @test de_compact_interval(1_366_534, 1_428_887) == "1,37–1,43\u00a0Mio."
    @test de_compact_interval(1_366_534, 1_428_887; sd = 15_900) == "1,37–1,43\u00a0Mio."
    @test de_compact_interval(10_100, 10_400) == "10,10–10,40\u00a0Tsd."
    # two different bounds never read the same, even with an sd wider than the interval
    @test de_compact_interval(1_390_000, 1_410_000; sd = 100_000) == "1,39–1,41\u00a0Mio."
    @test de_compact_interval(10_100.2, 10_100.7) == "10,100–10,101\u00a0Tsd."   # never finer than whole units
    # zero width: an exact value, once and in full
    @test de_compact_interval(1_397_680, 1_397_680) == "1.397.680"
    # an estimate with its interval: one unit, one rounding place
    @test de_compact_estimate(1_397_680, 1_366_534, 1_428_887) == "1,40\u00a0Mio. (1,37–1,43\u00a0Mio.)"
    @test de_compact_estimate(1_397_680, 1_366_534, 1_428_887; sd = 15_900) == "1,40\u00a0Mio. (1,37–1,43\u00a0Mio.)"
    @test de_compact_estimate(990_000, 950_000, 1_030_000) == "0,99\u00a0Mio. (0,95–1,03\u00a0Mio.)"
    @test de_compact_estimate(76_200, 60_100, 103_000) == "80\u00a0Tsd. (60–100\u00a0Tsd.)"
    @test de_compact_estimate(22_300, 13_000, 34_000) == "22\u00a0Tsd. (13–34\u00a0Tsd.)"
    @test de_compact_estimate(490, 420, 610) == "490 (420–610)"
    @test de_compact_estimate(1_397_680, 1_397_680, 1_397_680) == "1.397.680"
    @test de_compact_estimate(76_200, missing, 103_000) == "76\u00a0Tsd."
    @test de_compact_estimate(missing, 60_100, 103_000) == "–"
    # As a table cell: the estimate over the interval, the same texts as
    # de_compact_estimate (snag writing-estimate-935fa952).
    cell = sprint(show, "text/html", estimate_lines(2_270_000, 2_180_000, 2_370_000))
    @test cell == "<span class=\"region-explorer-estimate\"><span>2,27\u00a0Mio.</span> <small>(2,18–2,37\u00a0Mio.)</small></span>"
    for (est, lo, hi) in ((1_397_680, 1_366_534, 1_428_887), (979_463, 979_125, 1_009_172), (8_957, 7_426, 10_681),
                          (76_200, 60_100, 103_000), (490, 420, 610), (-1_200, -2_500, 300))
        text = replace(sprint(show, "text/html", estimate_lines(est, lo, hi)), r"<[^>]*>" => "")
        @test text == de_compact_estimate(est, lo, hi)
    end
    @test sprint(show, "text/html", estimate_lines(1_397_680, 1_366_534, 1_428_887; sd = 1_000)) ==
          "<span class=\"region-explorer-estimate\"><span>1,398\u00a0Mio.</span> <small>(1,367–1,429\u00a0Mio.)</small></span>"
    # Without an interval the cell is the number alone.
    @test estimate_lines(1_397_680, 1_397_680, 1_397_680) == "1.397.680"
    @test estimate_lines(76_200, missing, 103_000) == "76\u00a0Tsd."
    @test estimate_lines(missing, 60_100, 103_000) == "–"
    # A negative bound makes the range a "bis" range, as HTMXObjects'
    # format_interval writes it: a dash after a minus sign reads as one more
    # minus ("−60–30 Tsd.").
    @test de_compact_interval(-61_000, 30_000) == "−60 bis 30\u00a0Tsd."
    @test de_compact_interval(-61_000, -25_000) == "−61 bis −25\u00a0Tsd."
    @test de_compact_estimate(-42_000, -61_000, -25_000) == "−42\u00a0Tsd. (−61 bis −25\u00a0Tsd.)"
    @test sprint(show, "text/html", estimate_lines(-42_000, -61_000, -25_000)) ==
          "<span class=\"region-explorer-estimate\"><span>−42\u00a0Tsd.</span> <small>(−61 bis −25\u00a0Tsd.)</small></span>"
end

@testset "Risk helpers" begin
    @test risk_level(0.7) == "hoch"
    @test risk_level(0.4) == "mittel"
    @test risk_level(0.1) == "niedrig"
    @test risk_level(missing) === missing
    @test risk_level(0.7; labels = ("high", "mid", "low")) == "high"
end
