"""
Backtesting engine for generated signals.
"""
module Backtest

using DataFrames
using Dates
import ..Types

export run_backtest, compute_backtest_metrics, extract_signals

"""
Extract default signals from an AnalysisResult.
"""
function extract_signals(result::Types.AnalysisResult)::Vector{Types.Signal}
    return sort(result.amdx_signals, by=s -> s.time)
end

function _entry_index(open_times::AbstractVector{DateTime}, signal_time::DateTime, entry_mode::Symbol)
    idx = findfirst(t -> t >= signal_time, open_times)
    if isnothing(idx)
        return nothing
    end
    if entry_mode == :next_open
        return idx < length(open_times) ? idx + 1 : nothing
    end
    return idx
end

function _apply_slippage(price::Float64, side::Symbol, slippage_bps::Float64, is_entry::Bool)
    mult = slippage_bps / 10_000.0
    if side == :long
        return is_entry ? price * (1 + mult) : price * (1 - mult)
    else
        return is_entry ? price * (1 - mult) : price * (1 + mult)
    end
end

"""
Compute summary metrics from trade list and curve.
"""
function compute_backtest_metrics(trades::Vector{Types.Trade}, initial_capital::Float64, ending_equity::Float64)
    metrics = Dict{Symbol, Float64}()
    metrics[:trades] = length(trades)

    if isempty(trades)
        metrics[:net_pnl] = 0.0
        metrics[:return_pct] = 0.0
        metrics[:win_rate] = 0.0
        metrics[:profit_factor] = 0.0
        metrics[:max_drawdown_pct] = 0.0
        return metrics
    end

    net_pnls = [t.net_pnl for t in trades]
    wins = filter(x -> x > 0, net_pnls)
    losses = filter(x -> x < 0, net_pnls)

    metrics[:net_pnl] = ending_equity - initial_capital
    metrics[:return_pct] = (ending_equity / initial_capital - 1.0) * 100
    metrics[:win_rate] = length(wins) / length(trades) * 100
    metrics[:avg_trade] = sum(net_pnls) / length(net_pnls)

    gross_win = isempty(wins) ? 0.0 : sum(wins)
    gross_loss = isempty(losses) ? 0.0 : abs(sum(losses))
    metrics[:profit_factor] = gross_loss > 0 ? gross_win / gross_loss : (gross_win > 0 ? Inf : 0.0)

    peak = initial_capital
    max_dd = 0.0
    equity = initial_capital
    for pnl in net_pnls
        equity += pnl
        peak = max(peak, equity)
        dd = peak > 0 ? (peak - equity) / peak : 0.0
        max_dd = max(max_dd, dd)
    end
    metrics[:max_drawdown_pct] = max_dd * 100

    return metrics
end

"""
Run signal-based backtest on OHLCV dataframe.
"""
function run_backtest(df::DataFrame, signals::Vector{Types.Signal}; config::Types.BacktestConfig=Types.BacktestConfig())::Types.BacktestResult
    trades = Types.Trade[]
    equity_curve = Tuple{DateTime, Float64}[]

    if nrow(df) == 0
        return Types.BacktestResult(trades=trades, equity_curve=equity_curve, metrics=Dict{Symbol, Float64}())
    end

    df_sorted = sort(df, Symbol("Open Time"))
    open_times = df_sorted[!, Symbol("Open Time")]
    opens = df_sorted[!, :Open]
    highs = df_sorted[!, :High]
    lows = df_sorted[!, :Low]
    closes = df_sorted[!, :Close]

    equity = config.initial_capital
    push!(equity_curve, (open_times[1], equity))

    sorted_signals = sort(signals, by=s -> s.time)

    for sig in sorted_signals
        entry_idx = _entry_index(open_times, sig.time, config.entry_mode)
        if isnothing(entry_idx)
            continue
        end

        side = sig.signal
        stop = sig.stop_loss
        tp = sig.take_profit
        raw_entry = config.entry_mode == :next_open ? opens[entry_idx] : sig.entry
        entry = _apply_slippage(raw_entry, side, config.slippage_bps, true)

        risk_per_unit = side == :long ? entry - stop : stop - entry
        if risk_per_unit <= 0
            continue
        end

        capital_risk = equity * config.risk_per_trade
        qty = capital_risk / risk_per_unit
        if qty <= 0
            continue
        end

        exit_idx = nothing
        exit_price = NaN
        reason = :time_exit

        max_idx = min(length(open_times), entry_idx + config.max_holding_bars)
        for j in entry_idx:max_idx
            hit_stop = side == :long ? lows[j] <= stop : highs[j] >= stop
            hit_tp = side == :long ? highs[j] >= tp : lows[j] <= tp

            if hit_stop && hit_tp
                if config.intrabar_priority == :take_profit_first
                    exit_price = tp
                    reason = :take_profit
                else
                    exit_price = stop
                    reason = :stop_loss
                end
                exit_idx = j
                break
            elseif hit_stop
                exit_price = stop
                reason = :stop_loss
                exit_idx = j
                break
            elseif hit_tp
                exit_price = tp
                reason = :take_profit
                exit_idx = j
                break
            end
        end

        if isnothing(exit_idx)
            exit_idx = max_idx
            exit_price = closes[exit_idx]
            reason = exit_idx == length(open_times) ? :eod_exit : :time_exit
        end

        exit_exec = _apply_slippage(exit_price, side, config.slippage_bps, false)

        gross = side == :long ? (exit_exec - entry) * qty : (entry - exit_exec) * qty
        notional_in = entry * qty
        notional_out = exit_exec * qty
        fee = (notional_in + notional_out) * (config.fee_bps / 10_000.0)
        net = gross - fee
        equity += net

        push!(trades, Types.Trade(
            open_times[entry_idx],
            open_times[exit_idx],
            side,
            entry,
            exit_exec,
            qty,
            gross,
            net,
            fee,
            reason,
            exit_idx - entry_idx + 1
        ))

        push!(equity_curve, (open_times[exit_idx], equity))
    end

    metrics = compute_backtest_metrics(trades, config.initial_capital, equity)
    return Types.BacktestResult(trades=trades, equity_curve=equity_curve, metrics=metrics)
end

end # module
