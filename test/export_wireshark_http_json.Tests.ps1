$scriptPath = Join-Path $PSScriptRoot "..\export_wireshark_http_json.ps1"
. $scriptPath

Describe "export_wireshark_http_json" {
    It "parses duplicate headers and skips the request line" {
        $headers = Parse-HeaderLines -Lines @(
            "POST /api/login HTTP/1.1",
            "Host: example.test",
            "X-Test: one",
            "X-Test: two"
        ) -Kind "Request"

        $headers.Host | Should Be "example.test"
        $headers."X-Test".Count | Should Be 2
        $headers."X-Test"[0] | Should Be "one"
        $headers."X-Test"[1] | Should Be "two"
    }

    It "pairs request and response records and sorts by request time" {
        $earlyRequestPacket = [pscustomobject]@{
            _source = [pscustomobject]@{
                layers = [pscustomobject]@{
                    frame = [pscustomobject]@{
                        "frame.number" = "20"
                        "frame.time_epoch" = "100.000000"
                        "frame.time" = "Jul 05, 2026 10:00:00.000000000 CST"
                    }
                    tcp = [pscustomobject]@{
                        "tcp.stream" = "2"
                    }
                    http = [pscustomobject]@{
                        "http.request.method" = "GET"
                        "http.request.full_uri" = "http://example.test/early"
                        "http.request.line" = @(
                            "GET /early HTTP/1.1",
                            "Host: example.test"
                        )
                    }
                }
            }
        }

        $requestPacket = [pscustomobject]@{
            _source = [pscustomobject]@{
                layers = [pscustomobject]@{
                    frame = [pscustomobject]@{
                        "frame.number" = "10"
                        "frame.time_epoch" = "200.000000"
                        "frame.time" = "Jul 05, 2026 10:00:01.000000000 CST"
                    }
                    tcp = [pscustomobject]@{
                        "tcp.stream" = "1"
                    }
                    http = [pscustomobject]@{
                        "http.request.method" = "POST"
                        "http.request.full_uri" = "http://example.test/api"
                        "http.request.line" = @(
                            "POST /api HTTP/1.1",
                            "Host: example.test",
                            "Content-Type: application/json"
                        )
                        "http.file_data" = "{""ping"":true}"
                    }
                }
            }
        }

        $responsePacket = [pscustomobject]@{
            _source = [pscustomobject]@{
                layers = [pscustomobject]@{
                    frame = [pscustomobject]@{
                        "frame.number" = "11"
                        "frame.time_epoch" = "200.500000"
                        "frame.time" = "Jul 05, 2026 10:00:01.500000000 CST"
                    }
                    tcp = [pscustomobject]@{
                        "tcp.stream" = "1"
                    }
                    http = [pscustomobject]@{
                        "http.response.code" = "200"
                        "http.response.phrase" = "OK"
                        "http.request_in" = "10"
                        "http.response.line" = @(
                            "HTTP/1.1 200 OK",
                            "Content-Type: application/json"
                        )
                        "http.file_data" = "{""ok"":true}"
                    }
                }
            }
        }

        $records = Build-PairedRecords -Packets @($requestPacket, $responsePacket, $earlyRequestPacket)

        $records.Count | Should Be 2
        $records[0].request.url | Should Be "http://example.test/early"
        $records[0].response | Should Be $null
        $records[1].request.method | Should Be "POST"
        $records[1].response.status_code | Should Be 200
        $records[1].request.time_epoch | Should Be 200
        $records[1].response.time_epoch | Should Be 200.5
    }

    It "encodes hex payloads as base64 when text payload is unavailable" {
        $packet = [pscustomobject]@{
            _source = [pscustomobject]@{
                layers = [pscustomobject]@{
                    frame = [pscustomobject]@{
                        "frame.number" = "30"
                        "frame.time_epoch" = "300.000000"
                        "frame.time" = "Jul 05, 2026 10:00:02.000000000 CST"
                    }
                    tcp = [pscustomobject]@{
                        "tcp.stream" = "3"
                    }
                    http = [pscustomobject]@{
                        "http.request.method" = "POST"
                        "http.request.full_uri" = "http://example.test/binary"
                        "http.request.line" = @(
                            "POST /binary HTTP/1.1",
                            "Host: example.test"
                        )
                    }
                    data = [pscustomobject]@{
                        "data.data" = "41:42:43"
                    }
                }
            }
        }

        $record = New-RequestRecord -Packet $packet

        $record.request.body_text | Should Be $null
        $record.request.body_base64 | Should Be "QUJD"
        $record.request.body_source | Should Be "data.data"
    }

    It "parses ISO timestamp values into epoch seconds" {
        $packet = [pscustomobject]@{
            _source = [pscustomobject]@{
                layers = [pscustomobject]@{
                    frame = [pscustomobject]@{
                        "frame.time_epoch" = "2026-07-05T09:48:16.785274600Z"
                        "frame.time" = "Jul 05, 2026 17:48:16.785274600 China Standard Time"
                    }
                }
            }
        }

        $timeInfo = Get-PacketTimeInfo -Packet $packet

        $timeInfo.time | Should Be "Jul 05, 2026 17:48:16.785274600 China Standard Time"
        $timeInfo.time_epoch | Should BeGreaterThan 1751710000
    }
}
