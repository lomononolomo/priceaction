"""
Realtime signal polling and lightweight terminal UI helpers.
"""
module Realtime

using Dates
using DataFrames
import ..Types
using ..DataLoader
using ..Common
using ..FVG
using ..IFVG
using ..Liquidity
using ..AMT
using ..AMDX

export build_snapshot, render_signal_panel, stream_realtime_signals

function _analyze_for_realtime(df::DataFrame;
                               tools::Vector{Symbol},
                               settings::Types.AnalysisSettings)::Types.AnalysisResult
    run_all = :all in tools
    swings = Common.identify_swing_points(df)

    return Types.AnalysisResult(
        swings=swings,
        fvg=(run_all || :fvg in tools) ? FVG.identify_fvgs(df) : Types.FVG[],
        ifvg=(run_all || :ifvg in tools) ? IFVG.identify_ifvgs(df; settings=settings.ifvg) : Types.IFVG[],
        raids=(run_all || :raids in tools) ? Liquidity.identify_liquidity_raids(df, swings) : Types.LiquidityEvent[],
        sweeps=(run_all || :sweeps in tools) ? Liquidity.identify_liquidity_sweeps(df, swings) : Types.LiquidityEvent[],
        amt=(run_all || :amt in tools) ? AMT.compute_value_area(df) : nothing,
        amdx_phases=(run_all || :amdx in tools) ? AMDX.analyze_amdx_phases(df) : Dict{Symbol, Types.AMDXPhase}(),
        amdx_signals=(run_all || :amdx in tools) ? AMDX.generate_amdx_signals(df) : Types.Signal[]
    )
end

"""
Create a RealtimeSnapshot from latest dataframe + analysis result.
"""
function build_snapshot(df::DataFrame, result::Types.AnalysisResult, symbol::String, interval::String)::Types.RealtimeSnapshot
    if nrow(df) == 0
        return Types.RealtimeSnapshot(
            timestamp=now(),
            symbol=symbol,
            interval=interval,
            last_close=NaN,
            amdx_signal_count=0,
            latest_signal=nothing,
            fvg_count=0,
            ifvg_count=0,
            raid_count=0,
            sweep_count=0
        )
    end

    df_sorted = sort(df, Symbol("Open Time"))
    last_close = df_sorted[end, :Close]
    sorted_signals = sort(result.amdx_signals, by=s -> s.time)
    latest_signal = isempty(sorted_signals) ? nothing : sorted_signals[end]

    return Types.RealtimeSnapshot(
        timestamp=now(),
        symbol=symbol,
        interval=interval,
        last_close=last_close,
        amdx_signal_count=length(result.amdx_signals),
        latest_signal=latest_signal,
        fvg_count=length(result.fvg),
        ifvg_count=length(result.ifvg),
        raid_count=length(result.raids),
        sweep_count=length(result.sweeps)
    )
end

"""
Render terminal-friendly UI panel for snapshot.
"""
function render_signal_panel(snapshot::Types.RealtimeSnapshot)::String
    sig_line = if isnothing(snapshot.latest_signal)
        "Latest Signal: none"
    else
        s = snapshot.latest_signal
        "Latest Signal: $(s.signal) @ $(round(s.entry, digits=2)) (SL $(round(s.stop_loss, digits=2)), TP $(round(s.take_profit, digits=2)))"
    end

    return join([
        "╔════════════════════════════════════════════════════╗",
        "║ Realtime Signal Panel                              ║",
        "╠════════════════════════════════════════════════════╣",
        "║ Time: $(snapshot.timestamp)",
        "║ Symbol/TF: $(snapshot.symbol) / $(snapshot.interval)",
        "║ Last Close: $(round(snapshot.last_close, digits=4))",
        "║ FVG/IFVG: $(snapshot.fvg_count) / $(snapshot.ifvg_count)",
        "║ Raids/Sweeps: $(snapshot.raid_count) / $(snapshot.sweep_count)",
        "║ AMDX signals: $(snapshot.amdx_signal_count)",
        "║ $(sig_line)",
        "╚════════════════════════════════════════════════════╝"
    ], "\n")
end

"""
Poll market data periodically and invoke callback with snapshot/result/data.

Parameters:
- fetch_fn: injectable data loader for testing
- fallback_fn: optional fallback `(symbol, interval, error, iter, lookback_bars) -> DataFrame`
- callback: function `(snapshot, result, df) -> nothing`
"""
function stream_realtime_signals(symbol::String, interval::String;
                                 config::Types.RealtimeConfig=Types.RealtimeConfig(),
                                 analysis_settings::Types.AnalysisSettings=Types.AnalysisSettings(),
                                 fetch_fn::Function=DataLoader.fetch_binance_data,
                                 fallback_fn::Union{Function, Nothing}=nothing,
                                 callback::Function=(snapshot, result, df) -> println(render_signal_panel(snapshot)))
    iter = 0
    while config.iterations == 0 || iter < config.iterations
        iter += 1

        df = try
            fetch_fn(symbol, interval; limit=config.lookback_bars)
        catch err
            if isnothing(fallback_fn)
                rethrow(err)
            end
            fallback_fn(symbol, interval, err, iter, config.lookback_bars)
        end

        result = _analyze_for_realtime(df; tools=config.tools, settings=analysis_settings)
        snapshot = build_snapshot(df, result, symbol, interval)
        callback(snapshot, result, df)

        if config.iterations == 0 || iter < config.iterations
            sleep(config.refresh_seconds)
        end
    end

    return nothing
end

end # module
