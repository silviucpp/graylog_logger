# graylog_logger

[![Build Status](https://app.travis-ci.com/silviucpp/graylog_logger.svg?branch=main)](https://travis-ci.com/github/silviucpp/graylog_logger)
[![GitHub](https://img.shields.io/github/license/silviucpp/graylog_logger)](https://github.com/silviucpp/graylog_logger/blob/main/LICENSE)
[![Hex.pm](https://img.shields.io/hexpm/v/graylog_logger)](https://hex.pm/packages/graylog_logger)

OTP [logger][1] backend that sends log events to Graylog via GELF UDP Input.

## Quick start

Add to your `rebar.config`

```erlang
{deps, [graylog_logger]}.
```

add the logger handler settings to your `sys.config`

```erlang
{graylog_logger, [
    {logger,
        [
            {handler, graylog_logs, graylog_logger, #{
                level => info,
                config => #{
                    host => "localhost",
                    port => 12201,
                    inet_family => inet,
                    compression => disabled,
                    extra_fields => [
                        {<<"_env">>, <<"production">>}
                    ]
                },
                formatter => {
                    logger_formatter, #{
                        single_line => true,
                        template => [pid, " ", mfa,":",line, " => ", msg],
                        time_offset => "Z"
                    }
                },
                filters => [
                    %{remote_group_leader, {fun logger_filters:remote_gl/2, stop}},
                    %{progress, {fun logger_filters:progress/2, stop}},
                    %{sasl, {fun logger_filters:domain/2, {stop, sub, [otp, sasl]}}}
                ]
            }}
        ]}
]}
```

Or you can add it via logger API from your code:

```erlang
logger:add_handler(my_handler, graylog_logs, #{...}).
```

**Note:** It's not currently possible to set `graylog_logger` as `default` handler via `sys.config` (or add the handler there directly under the `kernel` app),
because `sys.config` is applied at `kernel` application start time and `graylog_logger` application depends on `kernel` application (cyclic dependency).

## Config properties

| Property                     | Description                                                                                        |
|------------------------------|----------------------------------------------------------------------------------------------------|
| host                         | Graylog GELP UDP host. Default to `localhost`.                                                     |
| port                         | Graylog GELP UDP host. Default to `12201`.                                                         |
| inet_family                  | Inet family. Default to `inet`.                                                                    |
| compression                  | Specify if data is compressed or not. Values: `zlib`, `gzip` or `disabled`. Default to `disabled`. |
| extra_fields                 | Extra fields to be added to the message event.                                                     |   

- Beside this custom settings, all other standard `logger:handler_config()` properties are accepted (`level`, `filters`, `formatter`).
- Multiple instances of `graylog_logger` handler can be started.

[1]:https://www.erlang.org/doc/apps/kernel/logger_chapter.html
