using Test
using Dates
using DataFrames
using PriceAction

function make_df()
    times = [DateTime(2024, 1, 1) + Minute(15) * i for i in 0:11]
    DataFrame(Dict(
        Symbol("Open Time") => times,
        :Open => [100.0, 101.0, 102.0, 103.0, 104.0, 106.0, 105.0, 104.0, 103.0, 102.0, 101.0, 100.0],
        :High => [101.0, 102.0, 103.0, 105.0, 107.0, 108.0, 106.0, 105.0, 104.0, 103.0, 102.0, 101.0],
        :Low => [99.0, 100.0, 101.0, 102.0, 103.0, 104.0, 103.0, 102.0, 101.0, 100.0, 99.0, 98.0],
        :Close => [100.5, 101.5, 102.5, 104.0, 106.0, 105.0, 104.0, 103.0, 102.0, 101.0, 100.0, 99.0],
        :Volume => [10.0, 11.0, 12.0, 13.0, 14.0, 16.0, 15.0, 14.0, 13.0, 12.0, 11.0, 10.0]
    ))
end

@testset "Typed and dict API" begin
    df = make_df()

    typed = analyze_price_action(df; tools=[:fvg, :ifvg, :amt], as_dict=false)
    @test typed isa PriceAction.Types.AnalysisResult
    @test typed.amt !== nothing

    legacy = analyze_price_action(df; tools=[:fvg, :ifvg, :amt], as_dict=true)
    @test legacy isa Dict{Symbol, Any}
    @test haskey(legacy, :fvg)
    @test haskey(legacy, :ifvg)
    @test haskey(legacy, :amt)
end

@testset "IFVG settings affect output" begin
    df = make_df()

    default_ifvg = IFVG.identify_ifvgs(df)
    strict_ifvg = IFVG.identify_ifvgs(df; settings=PriceAction.Types.IFVGSettings(max_wait_bars=1, display_bars=1))

    @test length(default_ifvg) >= length(strict_ifvg)
end

@testset "Data loader retry logic" begin
    calls = Ref(0)

    struct MockResponse
        status::Int
        body::Vector{UInt8}
    end

    good_body = "[[1704067200000,\"1\",\"2\",\"0.5\",\"1.5\",\"100\"]]"

    function flaky_get(url; readtimeout=1)
        calls[] += 1
        if calls[] < 3
            return MockResponse(500, UInt8[])
        end
        return MockResponse(200, Vector{UInt8}(codeunits(good_body)))
    end

    settings = PriceAction.Types.DataLoaderSettings(retries=3, retry_backoff_seconds=0.0, timeout_seconds=1)
    df = fetch_binance_data("BTCUSDT", "15m"; limit=1, settings=settings, http_get=flaky_get)

    @test nrow(df) == 1
    @test calls[] == 3
end

@testset "Backtest engine basic flow" begin
    df = make_df()
    t = df[!, Symbol("Open Time")]

    signals = [
        PriceAction.Types.Signal(Date(t[2]), t[2], :M, :long, 102.0, 100.0, 106.0, 0.0, 0.0, 0.0)
    ]

    cfg = PriceAction.Types.BacktestConfig(
        initial_capital=10_000.0,
        risk_per_trade=0.01,
        fee_bps=0.0,
        slippage_bps=0.0,
        entry_mode=:next_open,
        max_holding_bars=4
    )

    bt = Backtest.run_backtest(df, signals; config=cfg)

    @test length(bt.trades) == 1
    @test bt.metrics[:trades] == 1
    @test bt.trades[1].reason in (:take_profit, :stop_loss, :time_exit, :eod_exit)
end

@testset "Realtime stream callback" begin
    df = make_df()
    calls = Ref(0)

    function mock_fetch(symbol, interval; limit=500)
        return df
    end

    cfg = PriceAction.Types.RealtimeConfig(lookback_bars=100, refresh_seconds=0, iterations=2, tools=[:amdx])

    Realtime.stream_realtime_signals(
        "BTCUSDT",
        "15m";
        config=cfg,
        fetch_fn=mock_fetch,
        callback=(snapshot, result, got_df) -> begin
            calls[] += 1
            @test snapshot.symbol == "BTCUSDT"
            @test nrow(got_df) == nrow(df)
            @test result isa PriceAction.Types.AnalysisResult
        end
    )

    @test calls[] == 2
end


@testset "Realtime fallback fetch" begin
    df = make_df()
    calls = Ref(0)

    function failing_fetch(symbol, interval; limit=500)
        error("blocked")
    end

    function fallback(symbol, interval, err, iter, lookback_bars)
        calls[] += 1
        return df
    end

    cfg = PriceAction.Types.RealtimeConfig(lookback_bars=100, refresh_seconds=0, iterations=2, tools=[:amdx])

    Realtime.stream_realtime_signals(
        "BTCUSDT",
        "15m";
        config=cfg,
        fetch_fn=failing_fetch,
        fallback_fn=fallback,
        callback=(_snapshot, _result, got_df) -> begin
            @test nrow(got_df) == nrow(df)
        end
    )

    @test calls[] == 2
end
