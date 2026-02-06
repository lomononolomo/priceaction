#!/usr/bin/env julia
"""
PriceAction.jl - Start Script

Usage:
    julia start.jl [symbol] [interval]

Example:
    julia start.jl BTCUSDT 1h
"""

# Activate project environment
using Pkg
Pkg.activate(@__DIR__)

using PriceAction
using DataFrames

function main()
    # Parse command line arguments
    symbol = length(ARGS) >= 1 ? ARGS[1] : "BTCUSDT"
    interval = length(ARGS) >= 2 ? ARGS[2] : "15m"

    println("PriceAction.jl - Price Action Analysis Toolkit")
    println("=" ^ 50)
    println("Symbol: $symbol")
    println("Interval: $interval")
    println()

    # Fetch data (latest 1000 candles)
    println("Fetching data from Binance...")
    df = fetch_binance_data(symbol, interval; limit=1000)
    println("Loaded $(nrow(df)) candles")
    println()

    # Run analysis pipeline
    println("Running price action analysis pipeline...")
    typed_result = run_analysis_pipeline(df)

    # Print summary
    println("\n" * "=" ^ 50)
    println("ANALYSIS RESULTS")
    println("=" ^ 50)

    println("\nSwing Points: $(length(typed_result.swings))")
    println("  - Highs: $(count(s -> s.type == :high, typed_result.swings))")
    println("  - Lows: $(count(s -> s.type == :low, typed_result.swings))")

    println("\nFair Value Gaps: $(length(typed_result.fvg))")
    if !isempty(typed_result.fvg)
        bullish = count(f -> f.type == :bullish, typed_result.fvg)
        bearish = count(f -> f.type == :bearish, typed_result.fvg)
        println("  - Bullish: $bullish")
        println("  - Bearish: $bearish")
    end

    println("\nInverted FVGs: $(length(typed_result.ifvg))")
    if !isempty(typed_result.ifvg)
        bullish = count(f -> f.type == :bullish, typed_result.ifvg)
        bearish = count(f -> f.type == :bearish, typed_result.ifvg)
        println("  - Bullish: $bullish")
        println("  - Bearish: $bearish")
    end

    println("\nOrder Blocks: $(length(typed_result.ob))")
    if !isempty(typed_result.ob)
        bullish = count(o -> o.type == :bullish, typed_result.ob)
        bearish = count(o -> o.type == :bearish, typed_result.ob)
        println("  - Bullish: $bullish")
        println("  - Bearish: $bearish")
    end

    println("\nBreaker Blocks: $(length(typed_result.bb))")
    println("\nQuasimodo Patterns: $(length(typed_result.qm))")

    println("\nLiquidity Events:")
    println("  - Raids: $(length(typed_result.raids))")
    println("  - Sweeps: $(length(typed_result.sweeps))")

    if !isnothing(typed_result.amt)
        va = typed_result.amt
        println("\nValue Area (AMT):")
        println("  - POC: $(round(va.poc, digits=2))")
        println("  - VAH: $(round(va.vah, digits=2))")
        println("  - VAL: $(round(va.val, digits=2))")
    end

    println("\nAMDX Signals: $(length(typed_result.amdx_signals))")

    println("\n" * "=" ^ 50)
    println("Analysis complete!")

    return typed_result
end

# Run if called directly
if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
