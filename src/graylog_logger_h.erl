-module(graylog_logger_h).

-include_lib("kernel/include/logger.hrl").

-define(DEFAULT_HOST, {127,0,0,1}).
-define(DEFAULT_PORT, 12201).

% https://go2docs.graylog.org/6-3/getting_in_log_data/gelf.html

-define(CHUNK_GELF_ID, <<30,15>>).
-define(CHUNK_MAX_COUNT, 128).
-define(CHUNK_SIZE_LAN, 8154).
-define(CHUNK_SIZE_WAN, 1420).

-behaviour(gen_server).

-export([
    start_link/2,

    init/1,
    handle_call/3,
    handle_cast/2,
    handle_info/2,
    terminate/2,
    code_change/3
]).

-record(state, {
    hostname,
    formatter,
    extra_fields,
    compression,

    socket,
    address,
    port,
    chunk_size
}).

start_link(Id, Opts) ->
    gen_server:start_link({local, Id}, ?MODULE, Opts, []).

init([Config, Formatter]) ->
    {ok, update_config(Config, Formatter, #state {hostname = get_hostname()})}.

handle_call({update_config, Config, Formatter}, _From, State) ->
    {reply, ok, update_config(Config, Formatter, State)};
handle_call(_Request, _From, State) ->
    {reply, ok, State}.

handle_cast({log, Msg}, #state{hostname = Hostname, extra_fields = ExtraFields, formatter = Formatter, compression = Compression } = State) ->
    EncodedMessage = graylog_logger_gelf_encoder:encode(Msg, Hostname, ExtraFields, Formatter, Compression),
    send(EncodedMessage, byte_size(EncodedMessage), State),
    {noreply, State};
handle_cast(_Request, State) ->
    {noreply, State}.

handle_info(_Info, State) ->
    {noreply, State}.

terminate(_Reason, #state{socket = Socket}) ->
    safe_close_socket(Socket),
    ok.

code_change(_OldVsn, State, _Extra) ->
    {ok, State}.

% internals

update_config(Config, Formatter, #state{socket = Sock0} = State) ->
    safe_close_socket(Sock0),
    InetFamily = maps:get(inet_family, Config, inet),
    Host = maps:get(host, Config, ?DEFAULT_HOST),
    Port = maps:get(port, Config, ?DEFAULT_PORT),
    {ok, Address} = inet:getaddr(Host, InetFamily),
    {ok, Socket} = gen_udp:open(0, [binary, {active, false}, {sndbuf, 65536}]),
    State#state {
        socket = Socket,
        address = Address,
        port = Port,
        formatter = Formatter,
        extra_fields = maps:get(extra_fields, Config, []),
        compression = maps:get(compression, Config, disabled),
        chunk_size = maps:get(chunk_size, Config, ?CHUNK_SIZE_LAN)
    }.

safe_close_socket(undefined) ->
    ok;
safe_close_socket(Socket) ->
    catch gen_udp:close(Socket),
    ok.

get_hostname() ->
    graylog_logger_utils:to_binary(string:trim(os:cmd("hostname -f"))).

send(Msg, MsgLength, #state{socket = Socket, address = Address, port = Port, chunk_size = ChunkSize}) when MsgLength =< ChunkSize ->
    ok = gen_udp:send(Socket, Address, Port, Msg);
send(Msg, MsgLength, #state {chunk_size = ChunkSize} = State) ->
    ChunksNumber = get_chunks_number(MsgLength, ChunkSize),

    case ChunksNumber > ?CHUNK_MAX_COUNT of
        true ->
            ?LOG_ERROR("dropped message. number of chunks exceeded: ~p total bytes: ~p", [ChunksNumber, MsgLength]);
        _ ->
            chunk_send(crypto:strong_rand_bytes(8), 0, ChunksNumber, MsgLength, Msg, State)
    end.

chunk_send(_ChunkId, _SequenceNumber, _NumberOfChunks, _BodyLength, <<>>, _State) ->
    ok;
chunk_send(ChunkId, SequenceNumber, NumberOfChunks, BodyLength, Body, #state{socket = Socket, address = Address, port = Port, chunk_size = ChunkSize} = State) ->
    RealChunkSize = erlang:min(ChunkSize, BodyLength),
    <<BodyPart:RealChunkSize/binary, Rest/binary>> = Body,
    ChunkData = <<(?CHUNK_GELF_ID)/binary, ChunkId/binary, SequenceNumber:8/integer, NumberOfChunks:8/integer, BodyPart/binary>>,
    ok = gen_udp:send(Socket, Address, Port, ChunkData),
    chunk_send(ChunkId, SequenceNumber + 1, NumberOfChunks, BodyLength - RealChunkSize, Rest, State).

get_chunks_number(Size, Chunk) ->
    (Size + Chunk - 1) div Chunk.
