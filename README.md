# cPQC-Agg SNARK Benchmark

**Merkle Verification + CBDS Sub-circuits for cPQC-Agg**

Implementation and benchmark of the core SNARK sub-circuits for cPQC-Agg (Compact Post-Quantum Consensus Aggregation), part of the [LQ-1 Protocol](https://github.com/lq1-protocol).

## What This Proves

The circuit takes as **public inputs**: Merkle root R, block hash, block height, and k expected sample indices. It takes as **private witness**: k leaf values and their Merkle authentication paths.

It proves three things inside a single Groth16 SNARK:

1. **Merkle Path Verification** — All k Poseidon Merkle paths hash up to root R correctly
2. **CBDS Seed Derivation** — `seed = Poseidon(R, blockHash, blockHeight)` is computed correctly
3. **Index Derivation** — Each sample index = `Poseidon(seed, i) mod n` matches the expected index

These sub-circuits account for ~80% of the total cPQC-Agg SNARK circuit. The Falcon-1024 signature verification sub-circuit (NTT over Z_q[x]/(x^1024+1) as R1CS) is formally specified but deferred to LQ-1's production Plonky3 implementation.

## Benchmark Results

| Metric | Value |
|--------|-------|
| **R1CS Constraints** | 95,704 |
| **Proof Generation** | ~1.25 s |
| **Verification** | ~3 ms (Groth16, constant) |
| **Proof Size** | 128 bytes (3 group elements) |

Parameters: k=20 sampled paths, depth=8 (n ≤ 256), n=200 validators, Poseidon hash, Groth16 over BN128.

## Circuit Constraint Breakdown

| Component | Per-instance | Total (k=20) |
|-----------|-------------|--------------|
| Poseidon Merkle path × k | ~4,200 | 84,000 |
| CBDS derivation (seed + indices) | ~530 | 10,600 |
| Index range checks × k | ~55 | 1,100 |
| **Total (measured)** | — | **95,704** |

## Prerequisites

### Node.js (v18+)
```bash
node --version
```

### Rust (for Circom compiler)
```bash
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
source ~/.cargo/env
```

### Circom Compiler (2.2.x)
```bash
git clone https://github.com/iden3/circom.git
cd circom
cargo build --release
sudo cp target/release/circom /usr/local/bin/
circom --version
```

## Quick Start

### Step 1: Quick Test (k=2, ~30 seconds)
```bash
chmod +x quick_test.sh build_and_benchmark.sh
./quick_test.sh
```

If this prints "✅ SETUP WORKS" you're good.

### Step 2: Full Benchmark (k=20)
```bash
./build_and_benchmark.sh
```

Results are printed to terminal and saved to `benchmark_results.txt`.

## Files

| File | Purpose |
|------|---------|
| `cpqc_merkle.circom` | Main circuit (k=20, depth=8, n=200) |
| `cpqc_small_test.circom` | Small test circuit (k=2, depth=3, n=8) |
| `generate_input.js` | Builds 200-leaf Poseidon Merkle tree, generates test witness |
| `generate_input_small.js` | Small test witness generator |
| `build_and_benchmark.sh` | Full pipeline: compile → setup → prove → verify → benchmark |
| `quick_test.sh` | Quick validation with small circuit |

## Manual Step-by-Step

```bash
# 1. Install deps
npm init -y
npm install circomlib circomlibjs snarkjs

# 2. Generate inputs
node generate_input.js

# 3. Compile
mkdir -p build
circom cpqc_merkle.circom --r1cs --wasm --sym -l node_modules -o build

# 4. Check constraint count
npx snarkjs r1cs info build/cpqc_merkle.r1cs

# 5. Trusted setup
npx snarkjs powersoftau new bn128 18 pot18_0.ptau -v
npx snarkjs powersoftau contribute pot18_0.ptau pot18_1.ptau --name="test" -v -e="entropy"
npx snarkjs powersoftau prepare phase2 pot18_1.ptau pot18_final.ptau -v
npx snarkjs groth16 setup build/cpqc_merkle.r1cs pot18_final.ptau circuit.zkey
npx snarkjs zkey export verificationkey circuit.zkey vk.json

# 6. Generate witness
node build/cpqc_merkle_js/generate_witness.js \
    build/cpqc_merkle_js/cpqc_merkle.wasm input.json witness.wtns

# 7. Prove
npx snarkjs groth16 prove circuit.zkey witness.wtns proof.json public.json

# 8. Verify
npx snarkjs groth16 verify vk.json public.json proof.json
# Expected: snarkJS: OK!
```

## Related

- [LQ-1 Whitepaper](https://github.com/lq1-protocol/whitepaper) — Full protocol specification
- [cPQC-Agg Paper](https://github.com/lq1-protocol/cpqc-agg-paper) — Formal construction and security analysis

## License

MIT
