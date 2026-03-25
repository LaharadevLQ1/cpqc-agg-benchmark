#!/bin/bash
# ═══════════════════════════════════════════════════════════
# CPQC-Agg SNARK Full Build & Benchmark
# k=20, depth=8, n=200, Poseidon, Groth16 (BN128)
#
# Prerequisites: Node.js v18+, Circom 2.2.x
# ═══════════════════════════════════════════════════════════
set -e

echo "═══════════════════════════════════════════════════"
echo "  CPQC-Agg SNARK Full Benchmark"
echo "  k=20, depth=8, n=200, Poseidon, Groth16"
echo "═══════════════════════════════════════════════════"
echo ""

# Install deps if missing
if [ ! -d "node_modules" ]; then
    echo "[1/8] Installing dependencies..."
    npm init -y > /dev/null 2>&1
    npm install circomlib circomlibjs snarkjs > /dev/null 2>&1
else
    echo "[1/8] Dependencies already installed"
fi

# Generate full input
echo "[2/8] Generating test input (200-leaf Poseidon Merkle tree)..."
node generate_input.js

# Compile full circuit
echo "[3/8] Compiling full circuit (this takes ~1-2 minutes)..."
mkdir -p build
START_COMPILE=$(($(date +%s%N)/1000000))
circom cpqc_merkle.circom --r1cs --wasm --sym -l node_modules -o build
END_COMPILE=$(($(date +%s%N)/1000000))
COMPILE_MS=$((END_COMPILE - START_COMPILE))

# Get constraint count
CONSTRAINTS=$(npx snarkjs r1cs info build/cpqc_merkle.r1cs 2>&1 | grep -i 'constraint' | head -1)
echo "   $CONSTRAINTS"
echo "   Compilation time: ${COMPILE_MS} ms"

# Trusted setup (need pot18 for ~100k constraints)
echo "[4/8] Running Powers of Tau ceremony (pot18)..."
npx snarkjs powersoftau new bn128 18 pot18_0000.ptau -v > /dev/null 2>&1
npx snarkjs powersoftau contribute pot18_0000.ptau pot18_0001.ptau \
    --name="cpqc-bench" -v -e="random-entropy-$(date +%s)" > /dev/null 2>&1
npx snarkjs powersoftau prepare phase2 pot18_0001.ptau pot18_final.ptau -v > /dev/null 2>&1

# Groth16 setup
echo "[5/8] Running Groth16 setup..."
npx snarkjs groth16 setup build/cpqc_merkle.r1cs pot18_final.ptau circuit_0000.zkey > /dev/null 2>&1
npx snarkjs zkey contribute circuit_0000.zkey circuit_final.zkey \
    --name="cpqc-bench" -v -e="final-entropy-$(date +%s)" > /dev/null 2>&1
npx snarkjs zkey export verificationkey circuit_final.zkey verification_key.json > /dev/null 2>&1

# Generate witness
echo "[6/8] Generating witness..."
START_WITNESS=$(($(date +%s%N)/1000000))
node build/cpqc_merkle_js/generate_witness.js \
    build/cpqc_merkle_js/cpqc_merkle.wasm \
    input.json witness.wtns
END_WITNESS=$(($(date +%s%N)/1000000))
WITNESS_MS=$((END_WITNESS - START_WITNESS))
echo "   Witness generation: ${WITNESS_MS} ms"

# Generate proof
echo "[7/8] Generating Groth16 proof..."
START_PROVE=$(($(date +%s%N)/1000000))
npx snarkjs groth16 prove circuit_final.zkey witness.wtns proof.json public.json
END_PROVE=$(($(date +%s%N)/1000000))
PROVE_MS=$((END_PROVE - START_PROVE))
PROOF_SIZE=$(wc -c < proof.json)
echo "   Proof generation: ${PROVE_MS} ms"
echo "   Proof size (JSON): ${PROOF_SIZE} bytes"

# Verify proof
echo "[8/8] Verifying proof..."
START_VERIFY=$(($(date +%s%N)/1000000))
RESULT=$(npx snarkjs groth16 verify verification_key.json public.json proof.json 2>&1)
END_VERIFY=$(($(date +%s%N)/1000000))
VERIFY_MS=$((END_VERIFY - START_VERIFY))
echo "   Result: ${RESULT}"
echo "   Verification completed in ${VERIFY_MS} ms"

# ═══════════════════════════════════════════════════════════
# BENCHMARK SUMMARY
# ═══════════════════════════════════════════════════════════
echo ""
echo "═══════════════════════════════════════════════════"
echo "  CPQC-Agg SNARK Benchmark Results"
echo "═══════════════════════════════════════════════════"
echo ""
echo "  Circuit Parameters:"
echo "    k (sampled paths):    20"
echo "    depth (tree levels):  8"
echo "    n (validator set):    200"
echo "    Hash function:        Poseidon"
echo "    Proof system:         Groth16 (BN128)"
echo ""
echo "  Results:"
echo "    Compilation:          ${COMPILE_MS} ms"
echo "    Witness generation:   ${WITNESS_MS} ms"
echo "    Proof generation:     ${PROVE_MS} ms"
echo "    Verification:         ${VERIFY_MS} ms"
echo "    Proof size (JSON):    ${PROOF_SIZE} bytes"
echo "    Proof size (binary):  ~128 bytes (3 group elements)"
echo ""
echo "  Hardware: $(uname -m), $(nproc) cores"
echo "  OS: $(uname -s) $(uname -r)"
echo ""
echo "═══════════════════════════════════════════════════"
echo "  Use these numbers to replace [X], [Y], [Z]"
echo "  in Section 7.4 of the paper."
echo "═══════════════════════════════════════════════════"

# Save results to file
cat > benchmark_results.txt << EOF
CPQC-Agg SNARK Benchmark Results
=================================
Date: $(date -u +"%Y-%m-%d %H:%M:%S UTC")
Hardware: $(uname -m), $(nproc) cores
OS: $(uname -s) $(uname -r)

Circuit: k=20, depth=8, n=200, Poseidon, Groth16

Compilation:        ${COMPILE_MS} ms
Witness generation: ${WITNESS_MS} ms
Proof generation:   ${PROVE_MS} ms
Verification:       ${VERIFY_MS} ms
Proof size (JSON):  ${PROOF_SIZE} bytes
Proof size (binary): ~128 bytes

Verification result: ${RESULT}
EOF
echo "Results saved to benchmark_results.txt"

# Cleanup ceremony files
rm -f pot18_0000.ptau pot18_0001.ptau pot18_final.ptau circuit_0000.zkey
