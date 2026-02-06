"""
Inverted Fair Value Gap (IFVG) detection module.
"""
module IFVG

using DataFrames
using Dates
using ..Types

export identify_ifvgs

"""
    identify_ifvgs(df::DataFrame; settings::Types.IFVGSettings=Types.IFVGSettings()) -> Vector{Types.IFVG}

Identify Inverted Fair Value Gaps in price action.
- Bearish IFVG: A bullish FVG that gets invalidated (price returns below)
- Bullish IFVG: A bearish FVG that gets invalidated (price returns above)
"""
function identify_ifvgs(df::DataFrame; settings::Types.IFVGSettings=Types.IFVGSettings())::Vector{Types.IFVG}
    ifvgs = Types.IFVG[]

    df_sorted = sort(df, Symbol("Open Time"))
    n = nrow(df_sorted)
    if n < 5
        return ifvgs
    end

    open_times = df_sorted[!, Symbol("Open Time")]
    highs = df_sorted[!, :High]
    lows = df_sorted[!, :Low]
    closes = df_sorted[!, :Close]
    volumes = df_sorted[!, :Volume]

    @inbounds for i in 3:n-2
        # Bullish FVG invalidation -> Bearish IFVG
        if lows[i] > highs[i-2]
            start_price = highs[i-2]
            end_price = lows[i]
            bars_to_invalidate = 0
            invalidated = false
            invalidate_idx = 0

            max_bars = min(i + settings.max_wait_bars, n)
            for j in (i+1):max_bars
                bars_to_invalidate += 1
                if closes[j] < start_price
                    invalidated = true
                    invalidate_idx = j
                    break
                end
            end

            if invalidated
                display_end_idx = min(invalidate_idx + settings.display_bars, n)

                push!(ifvgs, Types.IFVG(
                    open_times[i-2],
                    open_times[i],
                    open_times[invalidate_idx],
                    open_times[display_end_idx],
                    start_price,
                    end_price,
                    :bearish,
                    i > 1 ? volumes[i-1] : 0.0,
                    volumes[i-1],
                    bars_to_invalidate
                ))
            end

        # Bearish FVG invalidation -> Bullish IFVG
        elseif highs[i] < lows[i-2]
            start_price = lows[i-2]
            end_price = highs[i]
            bars_to_invalidate = 0
            invalidated = false
            invalidate_idx = 0

            max_bars = min(i + settings.max_wait_bars, n)
            for j in (i+1):max_bars
                bars_to_invalidate += 1
                if closes[j] > start_price
                    invalidated = true
                    invalidate_idx = j
                    break
                end
            end

            if invalidated
                display_end_idx = min(invalidate_idx + settings.display_bars, n)

                push!(ifvgs, Types.IFVG(
                    open_times[i-2],
                    open_times[i],
                    open_times[invalidate_idx],
                    open_times[display_end_idx],
                    start_price,
                    end_price,
                    :bullish,
                    i > 1 ? volumes[i-1] : 0.0,
                    volumes[i-1],
                    bars_to_invalidate
                ))
            end
        end
    end

    return ifvgs
end

end # module
