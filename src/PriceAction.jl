"""
PriceAction.jl - High-performance Price Action Analysis Toolkit

A comprehensive Julia package for technical analysis including:
- Fair Value Gaps (FVG/IFVG)
- Order Blocks and Breaker Blocks
- Market Structure (BOS/CHOCH)
- Quasimodo Patterns
- Liquidity Events (Raids/Sweeps)
- Auction Market Theory (Value Area)
- AMDX Phase Analysis
- Key Levels Clustering
"""
module PriceAction

using Reexport

# Include types first (no dependencies)
include("types.jl")
@reexport using .Types

# Include data loader
include("data_loader.jl")
@reexport using .DataLoader

# Include common utilities (depends on Types)
include("tools/common.jl")
@reexport using .Common

# Include analysis tools (depend on Types and Common)
include("tools/fvg.jl")
@reexport using .FVG

include("tools/ifvg.jl")
@reexport using .IFVG

include("tools/bos.jl")
@reexport using .BOS

include("tools/ob.jl")
@reexport using .OB

include("tools/bb.jl")
@reexport using .BB

include("tools/qm.jl")
@reexport using .QM

include("tools/liquidity.jl")
@reexport using .Liquidity

include("tools/amt.jl")
@reexport using .AMT

include("tools/vp.jl")
@reexport using .VP

include("tools/amdx.jl")
@reexport using .AMDX

include("tools/kl.jl")
@reexport using .KL

# Include backtest/realtime modules
include("backtest.jl")
@reexport using .Backtest

include("realtime.jl")
@reexport using .Realtime

# Include dashboard
include("dashboard.jl")
@reexport using .Dashboard

# Convenience functions
export analyze_price_action, run_analysis_pipeline, add_volume_profile!, to_dict
export run_backtest_from_result, stream_realtime_signals_ui

"""
    run_analysis_pipeline(df; tools::Vector{Symbol}=[:all], settings::Types.AnalysisSettings=Types.AnalysisSettings()) -> Types.AnalysisResult

Run complete analysis pipeline and return typed result object.
"""
function run_analysis_pipeline(df; tools::Vector{Symbol}=[:all], settings::Types.AnalysisSettings=Types.AnalysisSettings())
    run_all = :all in tools

    # 1) Shared features
    swings = Common.identify_swing_points(df)

    # 2) Core pattern detection
    fvg = (run_all || :fvg in tools) ? FVG.identify_fvgs(df) : Types.FVG[]
    ifvg = (run_all || :ifvg in tools) ? IFVG.identify_ifvgs(df; settings=settings.ifvg) : Types.IFVG[]
    ob = (run_all || :ob in tools) ? OB.identify_order_blocks(df) : Types.OrderBlock[]
    bb = (run_all || :bb in tools) ? BB.identify_breaker_blocks(df) : Types.BreakerBlock[]
    qm = (run_all || :qm in tools) ? QM.identify_quasimodo_patterns(df) : Types.QuasimodoPattern[]

    bos = Types.MarketStructure[]
    if run_all || :bos in tools
        if hasproperty(df, :PivotHighValue) && hasproperty(df, :PivotLowValue)
            bos = BOS.identify_market_structures(df)
        end
    end

    # 3) Liquidity / market context
    raids = (run_all || :raids in tools) ? Liquidity.identify_liquidity_raids(df, swings) : Types.LiquidityEvent[]
    sweeps = (run_all || :sweeps in tools) ? Liquidity.identify_liquidity_sweeps(df, swings) : Types.LiquidityEvent[]
    amt = (run_all || :amt in tools) ? AMT.compute_value_area(df) : nothing

    # 4) Signals
    amdx_phases = Dict{Symbol, Types.AMDXPhase}()
    amdx_signals = Types.Signal[]
    if run_all || :amdx in tools
        amdx_phases = AMDX.analyze_amdx_phases(df)
        amdx_signals = AMDX.generate_amdx_signals(df)
    end

    # 5) Optional levels
    kl = Types.KeyLevel[]
    if run_all || :kl in tools
        if hasproperty(df, :PivotHighValue)
            kl = KL.find_key_levels(df)
        end
    end

    return Types.AnalysisResult(
        swings=swings,
        fvg=fvg,
        ifvg=ifvg,
        bos=bos,
        ob=ob,
        bb=bb,
        qm=qm,
        raids=raids,
        sweeps=sweeps,
        amt=amt,
        amdx_phases=amdx_phases,
        amdx_signals=amdx_signals,
        kl=kl,
        vp=nothing
    )
end

"""
    add_volume_profile!(result::Types.AnalysisResult, df)

Attach volume profile output to a typed analysis result.
"""
function add_volume_profile!(result::Types.AnalysisResult, df)
    result.vp = VP.identify_volume_profile_single_prints(df)
    return result
end

"""
    to_dict(result::Types.AnalysisResult) -> Dict{Symbol,Any}

Convert typed analysis result into backward-compatible dictionary form.
"""
function to_dict(result::Types.AnalysisResult)
    dict = Dict{Symbol, Any}(
        :swings => result.swings,
        :fvg => result.fvg,
        :ifvg => result.ifvg,
        :bos => result.bos,
        :ob => result.ob,
        :bb => result.bb,
        :qm => result.qm,
        :raids => result.raids,
        :sweeps => result.sweeps,
        :amdx_phases => result.amdx_phases,
        :amdx_signals => result.amdx_signals,
        :kl => result.kl
    )

    if !isnothing(result.amt)
        dict[:amt] = result.amt
    end
    if !isnothing(result.vp)
        dict[:vp] = result.vp
    end

    return dict
end


"""
    run_backtest_from_result(df, result; config=Types.BacktestConfig()) -> Types.BacktestResult

Run backtest using signals extracted from typed analysis result.
"""
function run_backtest_from_result(df, result::Types.AnalysisResult; config::Types.BacktestConfig=Types.BacktestConfig())
    signals = Backtest.extract_signals(result)
    return Backtest.run_backtest(df, signals; config=config)
end

"""
    stream_realtime_signals_ui(symbol, interval; realtime_config=Types.RealtimeConfig(), analysis_settings=Types.AnalysisSettings(), fetch_fn=fetch_binance_data)

Stream realtime signals and print a terminal panel each update.
"""
function stream_realtime_signals_ui(symbol::String, interval::String;
                                    realtime_config::Types.RealtimeConfig=Types.RealtimeConfig(),
                                    analysis_settings::Types.AnalysisSettings=Types.AnalysisSettings(),
                                    fetch_fn::Function=fetch_binance_data)
    return Realtime.stream_realtime_signals(
        symbol,
        interval;
        config=realtime_config,
        analysis_settings=analysis_settings,
        fetch_fn=fetch_fn,
        callback=(snapshot, _result, _df) -> println(Realtime.render_signal_panel(snapshot))
    )
end

"""
    analyze_price_action(df; tools::Vector{Symbol}=[:all], settings::Types.AnalysisSettings=Types.AnalysisSettings(), as_dict::Bool=true)

Run multiple price action analyses on the DataFrame.

Parameters:
- df: DataFrame with OHLCV data
- tools: Vector of tool symbols to run, or [:all] for everything
- settings: analysis settings
- as_dict: return legacy Dict when true, typed AnalysisResult when false

Available tools: :fvg, :ifvg, :bos, :ob, :bb, :qm, :raids, :sweeps, :amt, :amdx, :kl
"""
function analyze_price_action(df; tools::Vector{Symbol}=[:all], settings::Types.AnalysisSettings=Types.AnalysisSettings(), as_dict::Bool=true)
    result = run_analysis_pipeline(df; tools=tools, settings=settings)
    return as_dict ? to_dict(result) : result
end

end # module
