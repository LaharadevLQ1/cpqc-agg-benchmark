#!/bin/bash
# ═══════════════════════════════════════════════════════════
# Quick Test — compiles small circuit (k=2) and verifies
# Run this FIRST before the full benchmark
# ═══════════════════════════════════════════════════════════
set -e

echo "═══════════════════════════════════════════════════"
echo "  CPQC-Agg Quick Test (k=2, depth=3, n=8)"
echo "═══════════════════════════════════════════════════"

# Install deps if missing
if [ ! -d "node_modules" ]; then
    echo "[1/6] Installing dependencies..."
    npm init -y > /dev/null 2>&1
    npm install circomlib circomlibjs snarkjs > /dev/null 2>&1
else
    echo "[1/6] Dependencies already installed"
fi

# Generate small input
echo "[2/6] Generating test input..."
node generate_input_small.js

# Compile small circuit
echo "[3/6] Compiling small circuit..."
mkdir -p build_small
circom cpqc_small_test.circom --r1cs --wasm --sym -l node_modules -o build_small
echo "   Constraints: $(npx snarkjs r1cs info build_small/cpqc_small_test.r1cs 2>&1 | grep 'Constraints' | awk '{print $NF}')"

# Trusted setup (small powers of tau suffice for k=2)
echo "[4/6] Running trusted setup..."
npx snarkjs powersoftau new bn128 14 pot_0.ptau -v > /dev/null 2>&1
npx snarkjs powersoftau contribute pot_0.ptau pot_1.ptau --name="test" -v -e="quick-test" > /dev/null 2>&1
npx snarkjs powersoftau prepare phase2 pot_1.ptau pot_final.ptau -v > /dev/null 2>&1
npx snarkjs groth16 setup build_small/cpqc_small_test.r1cs pot_final.ptau circuit_0.zkey > /dev/null 2>&1
npx snarkjs zkey contribute circuit_0.zkey circuit_small.zkey --name="test" -v -e="entropy" > /dev/null 2>&1
npx snarkjs zkey export verificationkey circuit_small.zkey vk_small.json > /dev/null 2>&1

# Generate witness
echo "[5/6] Generating witness..."
node build_small/cpqc_small_test_js/generate_witness.js \
    build_small/cpqc_small_test_js/cpqc_small_test.wasm \
    input_small.json witness_small.wtns

# Prove and verify
echo "[6/6] Proving and verifying..."
npx snarkjs groth16 prove circuit_small.zkey witness_small.wtns proof_small.json public_small.json
RESULT=$(npx snarkjs groth16 verify vk_small.json public_small.json proof_small.json 2>&1)

echo ""
if echo "$RESULT" | grep -q "OK"; then
    echo "✅ SETUP WORKS — small circuit compiled, proved, and verified!"
    echo ""
    echo "Now run: ./build_and_benchmark.sh  for full k=20 benchmark"
else
    echo "❌ VERIFICATION FAILED"
    echo "$RESULT"
fi

# Cleanup
rm -f pot_0.ptau pot_1.ptau pot_final.ptau circuit_0.zkey
