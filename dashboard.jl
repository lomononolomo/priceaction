#!/usr/bin/env julia
"""
PriceAction.jl - Interactive Dashboard

Usage:
    julia dashboard.jl [symbol] [interval] [preset] [mode] [refresh_seconds] [iterations]

Example:
    julia dashboard.jl BTCUSDT 1h all static
    julia dashboard.jl ETHUSDT 15m liquidity realtime 30 20
"""

using Pkg
Pkg.activate(@__DIR__)

using PriceAction
using DataFrames
using PlotlyJS
using Dates

function build_demo_df(interval::String="15m"; limit::Int=1000, seed_price::Float64=43000.0)
    step = if interval == "1m"
        Minute(1)
    elseif interval == "5m"
        Minute(5)
    elseif interval == "15m"
        Minute(15)
    elseif interval == "1h"
        Hour(1)
    elseif interval == "4h"
        Hour(4)
    else
        Minute(15)
    end

    start_time = now(UTC) - step * (limit - 1)
    times = [start_time + step * i for i in 0:(limit - 1)]

    prices = Float64[]
    price = seed_price
    for i in 1:limit
        drift = 0.02 * sin(i / 12)
        noise = 0.05 * sin(i / 3)
        price = max(100.0, price * (1 + (drift + noise) / 100))
        push!(prices, price)
    end

    opens = [i == 1 ? prices[1] : prices[i-1] for i in 1:limit]
    closes = prices
    highs = [max(opens[i], closes[i]) * 1.002 for i in 1:limit]
    lows = [min(opens[i], closes[i]) * 0.998 for i in 1:limit]
    volumes = [1000.0 + 300.0 * abs(sin(i / 7)) for i in 1:limit]

    return DataFrame(Dict(
        Symbol("Open Time") => times,
        :Open => opens,
        :High => highs,
        :Low => lows,
        :Close => closes,
        :Volume => volumes
    ))
end

function render_once(symbol::String, interval::String, preset::Symbol)
    println("📊 Fetching data from Binance...")
    df = fetch_binance_data(symbol, interval; limit=1000)
    println("   ✓ Loaded $(nrow(df)) candles")

    println("🔍 Running price action analysis...")
    typed_result = run_analysis_pipeline(df)
    add_volume_profile!(typed_result, df)

    println("📈 Creating interactive chart...")
    chart = Dashboard.create_full_dashboard(
        df,
        typed_result,
        title="$symbol ($interval) - Price Action Dashboard",
        preset=preset
    )

    html_path = joinpath(@__DIR__, "chart.html")
    savefig(chart, html_path)
    println("💾 Saved: $html_path")

    snapshot = Realtime.build_snapshot(df, typed_result, symbol, interval)
    println(Realtime.render_signal_panel(snapshot))

    if Sys.isapple()
        run(`open $html_path`)
    elseif Sys.islinux()
        run(`xdg-open $html_path`)
    elseif Sys.iswindows()
        run(`cmd /c start $html_path`)
    end

    return (df=df, results=typed_result, chart=chart)
end

function render_realtime(symbol::String, interval::String, preset::Symbol, refresh_seconds::Int, iterations::Int)
    println("🔄 Realtime mode enabled: refresh=$(refresh_seconds)s iterations=$(iterations == 0 ? "∞" : string(iterations))")

    cfg = Types.RealtimeConfig(
        lookback_bars=1000,
        refresh_seconds=refresh_seconds,
        iterations=iterations,
        tools=[:all]
    )

    Realtime.stream_realtime_signals(
        symbol,
        interval;
        config=cfg,
        fallback_fn=(symbol, interval, err, iter, lookback_bars) -> begin
            println("⚠️ Binance fetch failed on iteration $iter: $(typeof(err))")
            println("   Falling back to demo data for UI continuity.")
            build_demo_df(interval; limit=lookback_bars)
        end,
        callback=(snapshot, result, df) -> begin
            add_volume_profile!(result, df)
            chart = Dashboard.create_full_dashboard(
                df,
                result,
                title="$symbol ($interval) - Realtime Dashboard",
                preset=preset
            )
            html_path = joinpath(@__DIR__, "chart.html")
            savefig(chart, html_path)

            println("\n=== Refresh @ $(snapshot.timestamp) ===")
            println(Realtime.render_signal_panel(snapshot))
            println("Updated chart: $html_path")
        end
    )

    return nothing
end

function run_dashboard()
    symbol = length(ARGS) >= 1 ? ARGS[1] : "BTCUSDT"
    interval = length(ARGS) >= 2 ? ARGS[2] : "15m"
    preset = length(ARGS) >= 3 ? Symbol(ARGS[3]) : :all
    mode = length(ARGS) >= 4 ? lowercase(ARGS[4]) : "static"
    refresh_seconds = length(ARGS) >= 5 ? parse(Int, ARGS[5]) : 30
    iterations = length(ARGS) >= 6 ? parse(Int, ARGS[6]) : 0

    println("PriceAction Dashboard | symbol=$symbol interval=$interval preset=$preset mode=$mode")

    if mode == "realtime"
        return render_realtime(symbol, interval, preset, refresh_seconds, iterations)
    end

    return render_once(symbol, interval, preset)
end

if abspath(PROGRAM_FILE) == @__FILE__
    run_dashboard()
end
