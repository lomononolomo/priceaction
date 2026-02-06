#!/usr/bin/env julia
"""
PriceAction.jl - Backtest CLI

Usage:
    julia backtest.jl [symbol] [interval] [risk_per_trade]

Example:
    julia backtest.jl BTCUSDT 15m 0.01
"""

using Pkg
Pkg.activate(@__DIR__)

using PriceAction
using DataFrames

function main()
    symbol = length(ARGS) >= 1 ? ARGS[1] : "BTCUSDT"
    interval = length(ARGS) >= 2 ? ARGS[2] : "15m"
    risk = length(ARGS) >= 3 ? parse(Float64, ARGS[3]) : 0.01

    println("PriceAction Backtest")
    println("====================")
    println("Symbol: $symbol")
    println("Interval: $interval")
    println("Risk per trade: $risk")

    df = fetch_binance_data(symbol, interval; limit=1000)
    result = run_analysis_pipeline(df; tools=[:amdx])

    cfg = Types.BacktestConfig(risk_per_trade=risk)
    bt = run_backtest_from_result(df, result; config=cfg)

    println("\nBacktest Metrics")
    println("---------------")
    for (k, v) in sort(collect(bt.metrics), by=x -> string(x[1]))
        println("$(rpad(string(k), 18)): $(round(v, digits=4))")
    end

    println("\nTrades: $(length(bt.trades))")
    if !isempty(bt.trades)
        t = bt.trades[end]
        println("Last trade: $(t.side) entry=$(round(t.entry_price, digits=2)) exit=$(round(t.exit_price, digits=2)) pnl=$(round(t.net_pnl, digits=2)) reason=$(t.reason)")
    end

    return bt
end

if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
