module Types

using Dates

export Candle, FVG, IFVG, OrderBlock, BreakerBlock, SwingPoint, MarketStructure
export LiquidityEvent, QuasimodoPattern, ValueArea, KeyLevel, AMDXPhase, Signal
export IFVGSettings, DataLoaderSettings, AnalysisSettings, AnalysisResult
export BacktestConfig, Trade, BacktestResult, RealtimeConfig, RealtimeSnapshot

struct Candle
    open_time::DateTime
    open::Float64
    high::Float64
    low::Float64
    close::Float64
    volume::Float64
end

struct SwingPoint
    date::DateTime
    price::Float64
    type::Symbol  # :high or :low
end

struct FVG
    start_time::DateTime
    end_time::DateTime
    start_price::Float64
    end_price::Float64
    type::Symbol  # :bullish or :bearish
    volume_before::Float64
    volume_after::Float64
    width::Float64
    mitigated::Bool
    days_to_mitigation::Union{Int, Nothing}
end

struct IFVG
    fvg_start_time::DateTime
    fvg_end_time::DateTime
    ifvg_time::DateTime
    display_end_time::DateTime
    start_price::Float64
    end_price::Float64
    type::Symbol  # :bullish or :bearish
    volume_before::Float64
    volume_after::Float64
    bars_to_invalidation::Int
end

struct OrderBlock
    date::DateTime
    high::Float64
    low::Float64
    width::Float64
    volume::Float64
    type::Symbol  # :bullish or :bearish
end

struct BreakerBlock
    ob_time::DateTime
    breaker_time::DateTime
    ob_high::Float64
    ob_low::Float64
    break_price::Float64
    type::Symbol  # :bullish_breaker or :bearish_breaker
end

struct MarketStructure
    date::DateTime
    price::Float64
    type::Symbol  # :bos_bull, :bos_bear, :choch_bull, :choch_bear
end

struct LiquidityEvent
    swept_datetime::DateTime
    swept_price::Float64
    swept_type::Symbol
    sweep_datetime::DateTime
    sweep_price::Float64
    sweep_type::Symbol  # :raid_high, :raid_low, :sweep_high, :sweep_low
end

struct QuasimodoPattern
    pattern::Symbol  # :qm_bearish or :iqm_bullish
    h1_date::DateTime
    h1_price::Float64
    l1_date::DateTime
    l1_price::Float64
    h2_date::DateTime
    h2_price::Float64
    l2_date::DateTime
    l2_price::Float64
end

struct ValueArea
    poc::Float64
    val::Float64
    vah::Float64
    profile::Vector{Tuple{Float64, Float64}}  # (price_bin, volume)
end

struct KeyLevel
    price::Float64
    cluster::Int
    count::Int
end

struct AMDXPhase
    phase::Symbol  # :A, :M, :D, :X
    start_time::DateTime
    end_time::DateTime
    high::Float64
    low::Float64
    avg_volume::Float64
    bullish_pct::Float64
end

struct Signal
    date::Date
    time::DateTime
    phase::Symbol
    signal::Symbol  # :long or :short
    entry::Float64
    stop_loss::Float64
    take_profit::Float64
    acc_high::Float64
    acc_low::Float64
    acc_range::Float64
end

"""
Settings for IFVG detection.
"""
Base.@kwdef struct IFVGSettings
    max_wait_bars::Int = 20
    display_bars::Int = 5
end

"""
Settings for data loader HTTP behavior.
"""
Base.@kwdef struct DataLoaderSettings
    retries::Int = 3
    retry_backoff_seconds::Float64 = 0.5
    timeout_seconds::Int = 15
end

"""
Global analysis settings.
"""
Base.@kwdef struct AnalysisSettings
    ifvg::IFVGSettings = IFVGSettings()
end

"""
Typed analysis result container.
"""
Base.@kwdef mutable struct AnalysisResult
    swings::Vector{SwingPoint} = SwingPoint[]
    fvg::Vector{FVG} = FVG[]
    ifvg::Vector{IFVG} = IFVG[]
    bos::Vector{MarketStructure} = MarketStructure[]
    ob::Vector{OrderBlock} = OrderBlock[]
    bb::Vector{BreakerBlock} = BreakerBlock[]
    qm::Vector{QuasimodoPattern} = QuasimodoPattern[]
    raids::Vector{LiquidityEvent} = LiquidityEvent[]
    sweeps::Vector{LiquidityEvent} = LiquidityEvent[]
    amt::Union{ValueArea, Nothing} = nothing
    amdx_phases::Dict{Symbol, AMDXPhase} = Dict{Symbol, AMDXPhase}()
    amdx_signals::Vector{Signal} = Signal[]
    kl::Vector{KeyLevel} = KeyLevel[]
    vp::Any = nothing
end

"""
Backtest runtime configuration.
"""
Base.@kwdef struct BacktestConfig
    initial_capital::Float64 = 10_000.0
    risk_per_trade::Float64 = 0.01
    fee_bps::Float64 = 4.0
    slippage_bps::Float64 = 1.0
    entry_mode::Symbol = :next_open
    intrabar_priority::Symbol = :stop_first
    max_holding_bars::Int = 96
end

"""
Single executed trade in backtest.
"""
struct Trade
    entry_time::DateTime
    exit_time::DateTime
    side::Symbol              # :long or :short
    entry_price::Float64
    exit_price::Float64
    qty::Float64
    gross_pnl::Float64
    net_pnl::Float64
    fee_paid::Float64
    reason::Symbol            # :take_profit, :stop_loss, :time_exit, :eod_exit
    bars_held::Int
end

"""
Backtest result bundle with trades, curve and metrics.
"""
Base.@kwdef struct BacktestResult
    trades::Vector{Trade} = Trade[]
    equity_curve::Vector{Tuple{DateTime, Float64}} = Tuple{DateTime, Float64}[]
    metrics::Dict{Symbol, Float64} = Dict{Symbol, Float64}()
end

"""
Realtime polling configuration for live chart/signal reading.
"""
Base.@kwdef struct RealtimeConfig
    lookback_bars::Int = 500
    refresh_seconds::Int = 30
    iterations::Int = 0            # 0 = infinite loop
    tools::Vector{Symbol} = [:fvg, :ifvg, :raids, :sweeps, :amt, :amdx]
end

"""
Realtime snapshot for terminal/UI rendering.
"""
Base.@kwdef struct RealtimeSnapshot
    timestamp::DateTime
    symbol::String
    interval::String
    last_close::Float64
    amdx_signal_count::Int
    latest_signal::Union{Signal, Nothing}
    fvg_count::Int
    ifvg_count::Int
    raid_count::Int
    sweep_count::Int
end

end # module
