#!/usr/bin/env python3
"""Sends data to every client as fast as it will take it, for measuring how
quickly the C64 Ultimate can READ_SOCKET when data is always waiting.

    python scripts/stream_server.py [port] [bytes_per_second]

port defaults to 6400 (stop the relay first if it runs on the same machine).
bytes_per_second defaults to 0, meaning as fast as possible. Whatever the
client sends (socktest sends $FF $02, then NULs) is read and ignored.
The stream is the letters A to Z, so it never contains $FF.
"""
import asyncio
import sys

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 6400
RATE = int(sys.argv[2]) if len(sys.argv) > 2 else 0
CHUNK = (b"ABCDEFGHIJKLMNOPQRSTUVWXYZ" * 20)[:512]


async def drain(reader):
    try:
        while await reader.read(4096):
            pass
    except ConnectionError:
        pass


async def client(reader, writer):
    peer = writer.get_extra_info("peername")
    print("connected", peer, flush=True)
    asyncio.create_task(drain(reader))
    sent = 0
    try:
        while True:
            writer.write(CHUNK)
            await writer.drain()
            sent += len(CHUNK)
            if RATE:
                await asyncio.sleep(len(CHUNK) / RATE)
    except (ConnectionError, asyncio.CancelledError):
        pass
    print("closed", peer, "after", sent, "bytes", flush=True)


async def main():
    server = await asyncio.start_server(client, "0.0.0.0", PORT)
    print(f"streaming on port {PORT}" + (f" at {RATE} B/s" if RATE else " at full speed"), flush=True)
    async with server:
        await server.serve_forever()


asyncio.run(main())
