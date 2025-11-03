-module(graylog_logger_gelf_encoder).

-define(GELF_VERSION, <<"1.1">>).

-export([
    encode/5
]).

% no_formatter and hostname and extra_fields inside event are related to some internal functionality.

encode(#{level := Level, meta := Meta} = Event, Hostname, ExtraFields0, Formatter, Compression) ->
    ExtraFields = case maps:get(extra_fields, Event, null) of
        null ->
            ExtraFields0;
        EventExtraMap ->
            maps:to_list(maps:merge(maps:from_list(ExtraFields0), EventExtraMap))
    end,

    do_compression(graylog_logger_utils:safe_json_encode([
        {<<"version">>, ?GELF_VERSION},
        {<<"host">>, maps:get(hostname, Event, Hostname)},
        {<<"timestamp">>, erlang:trunc(maps:get(time, Meta)/1000000)},
        {<<"short_message">>, format_message(Event, Formatter)},
        {<<"level">>, severity2int(Level)} | append_metadata(maps:to_list(Meta), ExtraFields)
    ]), Compression).

% internals

append_metadata([{K, V}|T], ExtraFields) ->
    case K of
        time ->
            append_metadata(T, ExtraFields);
        _->
            append_metadata(T, [{graylog_logger_utils:to_binary(K), graylog_logger_utils:to_binary(V)} | ExtraFields])
    end;
append_metadata([], ExtraFields) ->
    ExtraFields.

format_message(Event, {FormatterModule, FormatterConfig}) ->
    case maps:get(no_formatter, Event, false) of
        true ->
            maps:get(msg, Event);
        _ ->
            graylog_logger_utils:to_binary(FormatterModule:format(Event, FormatterConfig))
    end.

do_compression(Data, gzip) ->
    zlib:gzip(Data);
do_compression(Data, zlib) ->
    zlib:compress(Data);
do_compression(Data, _) ->
    Data.

severity2int(debug) ->
    7;
severity2int(info) ->
    6;
severity2int(notice) ->
    5;
severity2int(warning) ->
    4;
severity2int(error) ->
    3;
severity2int(critical) ->
    2;
severity2int(alert) ->
    1;
severity2int(emergency) ->
    0;
severity2int(_) ->
    7.
