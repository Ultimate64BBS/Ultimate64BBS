; lz4test.asm - the installer's LZ4 decoder on its own, run by tests/lz4sim.py
        .enc "none"
        * = $0800
        .include "../src/lz4.asm"
