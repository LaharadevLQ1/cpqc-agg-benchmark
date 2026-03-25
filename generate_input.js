// ═══════════════════════════════════════════════════════════
// CPQC-Agg Witness Generator
// Builds a 200-leaf Poseidon Merkle tree and generates
// circuit inputs for k=20 sampled paths
// ═══════════════════════════════════════════════════════════

const { buildPoseidon } = require("circomlibjs");
const crypto = require("crypto");
const fs = require("fs");

const K = 20;       // number of sampled paths
const DEPTH = 8;    // tree depth
const N = 200;      // validator set size
const TREE_SIZE = 1 << DEPTH;  // 256 (padded)

async function main() {
    console.log("═══════════════════════════════════════════════════");
    console.log("  CPQC-Agg Witness Generator");
    console.log("  k=%d, depth=%d, n=%d, tree_size=%d", K, DEPTH, N, TREE_SIZE);
    console.log("═══════════════════════════════════════════════════\n");

    const poseidon = await buildPoseidon();
    const F = poseidon.F;

    function hash2(a, b) {
        return F.toObject(poseidon([a, b]));
    }

    function hash3(a, b, c) {
        return F.toObject(poseidon([a, b, c]));
    }

    // ═══════════════════════════════════════
    // STEP 1: Generate leaves
    // ═══════════════════════════════════════
    console.log("Step 1: Generating %d leaves...", TREE_SIZE);
    const leaves = [];
    for (let i = 0; i < TREE_SIZE; i++) {
        // Simulate: leaf = Poseidon(sigHash, pkHash, validatorIndex)
        const sigHash = BigInt("0x" + crypto.randomBytes(16).toString("hex"));
        const pkHash = BigInt("0x" + crypto.randomBytes(16).toString("hex"));
        leaves.push(hash3(sigHash, pkHash, BigInt(i)));
    }
    console.log("   ✅ %d leaves generated", leaves.length);

    // ═══════════════════════════════════════
    // STEP 2: Build Merkle tree
    // ═══════════════════════════════════════
    console.log("Step 2: Building Poseidon Merkle tree (depth=%d)...", DEPTH);
    const tree = [leaves.slice()];
    for (let level = 0; level < DEPTH; level++) {
        const currentLevel = tree[level];
        const nextLevel = [];
        for (let i = 0; i < currentLevel.length; i += 2) {
            nextLevel.push(hash2(currentLevel[i], currentLevel[i + 1]));
        }
        tree.push(nextLevel);
    }
    const merkleRoot = tree[DEPTH][0];
    console.log("   ✅ Root: %s...", merkleRoot.toString().substring(0, 30));

    // ═══════════════════════════════════════
    // STEP 3: CBDS seed derivation
    // ═══════════════════════════════════════
    console.log("Step 3: Deriving CBDS seed...");
    const blockHash = BigInt("0x" + crypto.randomBytes(16).toString("hex"));
    const blockHeight = BigInt(42);
    const seed = hash3(merkleRoot, blockHash, blockHeight);
    console.log("   ✅ Seed: %s...", seed.toString().substring(0, 30));

    // ═══════════════════════════════════════
    // STEP 4: Derive sample indices
    // ═══════════════════════════════════════
    console.log("Step 4: Deriving %d sample indices...", K);
    const sampleIndices = [];
    for (let i = 0; i < K; i++) {
        const rawIndex = hash2(seed, BigInt(i));
        // mod 256 (8-bit extraction, matching circuit logic)
        const idx = Number(rawIndex % BigInt(256));
        sampleIndices.push(idx);
    }
    console.log("   ✅ Indices: [%s]", sampleIndices.join(", "));

    // ═══════════════════════════════════════
    // STEP 5: Extract Merkle paths
    // ═══════════════════════════════════════
    function getMerklePath(leafIndex) {
        const pathElements = [];
        const pathIndices = [];
        let currentIndex = leafIndex;

        for (let level = 0; level < DEPTH; level++) {
            const isRight = currentIndex % 2;
            const siblingIndex = isRight ? currentIndex - 1 : currentIndex + 1;

            pathElements.push(tree[level][siblingIndex].toString());
            pathIndices.push(isRight ? 1 : 0);

            currentIndex = Math.floor(currentIndex / 2);
        }

        return { pathElements, pathIndices };
    }

    // ═══════════════════════════════════════
    // STEP 6: Build circuit input JSON
    // ═══════════════════════════════════════
    const input = {
        // Public inputs
        merkleRoot: merkleRoot.toString(),
        blockHash: blockHash.toString(),
        blockHeight: blockHeight.toString(),
        expectedIndices: sampleIndices.map(idx => idx.toString()),

        // Private inputs (witness)
        leaves: sampleIndices.map(idx => leaves[idx].toString()),
        pathElements: [],
        pathIndices: [],
    };

    for (let i = 0; i < K; i++) {
        const { pathElements, pathIndices } = getMerklePath(sampleIndices[i]);
        input.pathElements.push(pathElements);
        input.pathIndices.push(pathIndices.map(x => x.toString()));
    }

    // ═══════════════════════════════════════
    // STEP 7: Write input.json
    // ═══════════════════════════════════════
    fs.writeFileSync("input.json", JSON.stringify(input, null, 2));
    console.log("\n✅ input.json written successfully");
    console.log("   - %d sampled leaves with Merkle paths", K);
    console.log("   - Tree depth: %d", DEPTH);
    console.log("   - Validator set: %d", N);
    console.log("   - Merkle root: %s...", merkleRoot.toString().substring(0, 30));

    // ═══════════════════════════════════════
    // Verification: check one path manually
    // ═══════════════════════════════════════
    console.log("\n--- Manual verification of first path ---");
    const testIdx = sampleIndices[0];
    const testPath = getMerklePath(testIdx);
    let current = leaves[testIdx];
    for (let level = 0; level < DEPTH; level++) {
        const sibling = BigInt(testPath.pathElements[level]);
        if (testPath.pathIndices[level] === 0) {
            current = hash2(current, sibling);
        } else {
            current = hash2(sibling, current);
        }
    }
    console.log("Computed root: %s...", current.toString().substring(0, 30));
    console.log("Expected root: %s...", merkleRoot.toString().substring(0, 30));
    console.log("Match: %s", current === merkleRoot ? "✅ YES" : "❌ NO");
}

main().catch(console.error);
