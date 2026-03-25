// ═══════════════════════════════════════════════════════════
// CPQC-Agg Small Test Witness Generator
// k=2, depth=3, n=8 — for quick compilation testing
// ═══════════════════════════════════════════════════════════

const { buildPoseidon } = require("circomlibjs");
const crypto = require("crypto");
const fs = require("fs");

const K = 2;
const DEPTH = 3;
const N = 8;
const TREE_SIZE = 1 << DEPTH;  // 8

async function main() {
    const poseidon = await buildPoseidon();
    const F = poseidon.F;

    function hash2(a, b) { return F.toObject(poseidon([a, b])); }
    function hash3(a, b, c) { return F.toObject(poseidon([a, b, c])); }

    // Generate leaves
    const leaves = [];
    for (let i = 0; i < TREE_SIZE; i++) {
        const sigHash = BigInt("0x" + crypto.randomBytes(16).toString("hex"));
        const pkHash = BigInt("0x" + crypto.randomBytes(16).toString("hex"));
        leaves.push(hash3(sigHash, pkHash, BigInt(i)));
    }

    // Build Merkle tree
    const tree = [leaves.slice()];
    for (let level = 0; level < DEPTH; level++) {
        const curr = tree[level];
        const next = [];
        for (let i = 0; i < curr.length; i += 2) {
            next.push(hash2(curr[i], curr[i + 1]));
        }
        tree.push(next);
    }
    const merkleRoot = tree[DEPTH][0];

    // CBDS
    const blockHash = BigInt("0x" + crypto.randomBytes(16).toString("hex"));
    const blockHeight = BigInt(1);
    const seed = hash3(merkleRoot, blockHash, blockHeight);

    const sampleIndices = [];
    for (let i = 0; i < K; i++) {
        const rawIndex = hash2(seed, BigInt(i));
        sampleIndices.push(Number(rawIndex % BigInt(N)));
    }

    // Extract paths
    function getMerklePath(leafIndex) {
        const pathElements = [];
        const pathIndices = [];
        let idx = leafIndex;
        for (let level = 0; level < DEPTH; level++) {
            const isRight = idx % 2;
            const sibling = isRight ? idx - 1 : idx + 1;
            pathElements.push(tree[level][sibling].toString());
            pathIndices.push(isRight ? 1 : 0);
            idx = Math.floor(idx / 2);
        }
        return { pathElements, pathIndices };
    }

    const input = {
        merkleRoot: merkleRoot.toString(),
        blockHash: blockHash.toString(),
        blockHeight: blockHeight.toString(),
        expectedIndices: sampleIndices.map(i => i.toString()),
        leaves: sampleIndices.map(i => leaves[i].toString()),
        pathElements: [],
        pathIndices: [],
    };

    for (let i = 0; i < K; i++) {
        const p = getMerklePath(sampleIndices[i]);
        input.pathElements.push(p.pathElements);
        input.pathIndices.push(p.pathIndices.map(x => x.toString()));
    }

    fs.writeFileSync("input_small.json", JSON.stringify(input, null, 2));
    console.log("✅ input_small.json written (k=2, depth=3, n=8)");
    console.log("   Sample indices: [%s]", sampleIndices.join(", "));

    // Verify
    let current = leaves[sampleIndices[0]];
    const path = getMerklePath(sampleIndices[0]);
    for (let l = 0; l < DEPTH; l++) {
        const sib = BigInt(path.pathElements[l]);
        current = path.pathIndices[l] === 0 ? hash2(current, sib) : hash2(sib, current);
    }
    console.log("   Root match: %s", current === merkleRoot ? "✅ YES" : "❌ NO");
}

main().catch(console.error);
