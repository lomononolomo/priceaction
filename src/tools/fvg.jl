"""
Fair Value Gap (FVG) detection module.
"""
module FVG

using DataFrames
using Dates
using ..Types

export identify_fvgs

"""
    identify_fvgs(df::DataFrame) -> Vector{Types.FVG}

Identify Fair Value Gaps in price action.
- Bullish FVG: Current bar's low > high two bars ago
- Bearish FVG: Current bar's high < low two bars ago
Also tracks mitigation status.
"""
function identify_fvgs(df::DataFrame)::Vector{Types.FVG}
    fvgs = Types.FVG[]

    # Sort by Open Time
    df_sorted = sort(df, Symbol("Open Time"))
    n = nrow(df_sorted)
    if n < 5
        return fvgs
    end

    open_times = df_sorted[!, Symbol("Open Time")]
    highs = df_sorted[!, :High]
    lows = df_sorted[!, :Low]
    volumes = df_sorted[!, :Volume]

    @inbounds for i in 3:n-2
        two_bars_ago_high = highs[i-2]
        two_bars_ago_low = lows[i-2]
        current_low = lows[i]
        current_high = highs[i]

        # Bullish FVG: Current low > high two bars ago
        if current_low > two_bars_ago_high
            width = current_low - two_bars_ago_high
            mitigated = false
            days_to_mitigation = 0

            for j in (i+1):n
                days_to_mitigation += 1
                if lows[j] <= two_bars_ago_high
                    mitigated = true
                    break
                end
            end

            push!(fvgs, Types.FVG(
                open_times[i-2],
                open_times[i],
                two_bars_ago_high,
                current_low,
                :bullish,
                i > 1 ? volumes[i-1] : 0.0,
                i < n ? volumes[i+1] : 0.0,
                width,
                mitigated,
                mitigated ? days_to_mitigation : nothing
            ))

        # Bearish FVG: Current high < low two bars ago
        elseif current_high < two_bars_ago_low
            width = two_bars_ago_low - current_high
            mitigated = false
            days_to_mitigation = 0

            for j in (i+1):n
                days_to_mitigation += 1
                if highs[j] >= two_bars_ago_low
                    mitigated = true
                    break
                end
            end

            push!(fvgs, Types.FVG(
                open_times[i-2],
                open_times[i],
                two_bars_ago_low,
                current_high,
                :bearish,
                i > 1 ? volumes[i-1] : 0.0,
                i < n ? volumes[i+1] : 0.0,
                width,
                mitigated,
                mitigated ? days_to_mitigation : nothing
            ))
        end
    end

    return fvgs
end

end # module
