pragma circom 2.1.6;

// ═══════════════════════════════════════════════════════════
// CPQC-Agg: Small Test Circuit (k=2, depth=3, n=8)
// 
// Same logic as cpqc_merkle.circom but with small parameters
// for quick compilation and testing (~2,367 constraints)
// ═══════════════════════════════════════════════════════════

include "node_modules/circomlib/circuits/poseidon.circom";
include "node_modules/circomlib/circuits/comparators.circom";
include "node_modules/circomlib/circuits/bitify.circom";

template PoseidonMerkleVerify(depth) {
    signal input leaf;
    signal input pathElements[depth];
    signal input pathIndices[depth];
    signal input root;
    signal output verified;

    component hashers[depth];
    signal levelHashes[depth + 1];

    levelHashes[0] <== leaf;

    for (var i = 0; i < depth; i++) {
        hashers[i] = Poseidon(2);
        hashers[i].inputs[0] <== levelHashes[i] + pathIndices[i] * (pathElements[i] - levelHashes[i]);
        hashers[i].inputs[1] <== pathElements[i] + pathIndices[i] * (levelHashes[i] - pathElements[i]);
        levelHashes[i + 1] <== hashers[i].out;
    }

    component rootCheck = IsEqual();
    rootCheck.in[0] <== levelHashes[depth];
    rootCheck.in[1] <== root;
    verified <== rootCheck.out;
}

template CBDSSeedDerivation() {
    signal input merkleRoot;
    signal input blockHash;
    signal input blockHeight;
    signal output seed;

    component hasher = Poseidon(3);
    hasher.inputs[0] <== merkleRoot;
    hasher.inputs[1] <== blockHash;
    hasher.inputs[2] <== blockHeight;
    seed <== hasher.out;
}

template CBDSIndexDerivation(k, n, maxBits) {
    signal input seed;
    signal output indices[k];

    component hashers[k];
    component n2b[k];

    for (var i = 0; i < k; i++) {
        hashers[i] = Poseidon(2);
        hashers[i].inputs[0] <== seed;
        hashers[i].inputs[1] <== i;

        n2b[i] = Num2Bits(maxBits);
        n2b[i].in <== hashers[i].out;

        signal partial[k][8];
        signal acc[k][9];
        acc[i][0] <== 0;
        for (var b = 0; b < 8; b++) {
            partial[i][b] <== n2b[i].out[b] * (1 << b);
            acc[i][b + 1] <== acc[i][b] + partial[i][b];
        }
        indices[i] <== acc[i][8];
    }
}

template CPQCAggVerifier(k, depth, n) {
    signal input merkleRoot;
    signal input blockHash;
    signal input blockHeight;
    signal input expectedIndices[k];
    signal input leaves[k];
    signal input pathElements[k][depth];
    signal input pathIndices[k][depth];
    signal output verified;

    component pathVerifiers[k];
    signal pathResults[k];

    for (var i = 0; i < k; i++) {
        pathVerifiers[i] = PoseidonMerkleVerify(depth);
        pathVerifiers[i].leaf <== leaves[i];
        pathVerifiers[i].root <== merkleRoot;
        for (var j = 0; j < depth; j++) {
            pathVerifiers[i].pathElements[j] <== pathElements[i][j];
            pathVerifiers[i].pathIndices[j] <== pathIndices[i][j];
        }
        pathResults[i] <== pathVerifiers[i].verified;
    }

    component cbdsSeed = CBDSSeedDerivation();
    cbdsSeed.merkleRoot <== merkleRoot;
    cbdsSeed.blockHash <== blockHash;
    cbdsSeed.blockHeight <== blockHeight;

    component cbdsIndices = CBDSIndexDerivation(k, n, 64);
    cbdsIndices.seed <== cbdsSeed.seed;

    component indexChecks[k];
    signal indexResults[k];

    for (var i = 0; i < k; i++) {
        indexChecks[i] = IsEqual();
        indexChecks[i].in[0] <== cbdsIndices.indices[i];
        indexChecks[i].in[1] <== expectedIndices[i];
        indexResults[i] <== indexChecks[i].out;
    }

    signal accumPath[k];
    signal accumIndex[k];

    accumPath[0] <== pathResults[0];
    accumIndex[0] <== indexResults[0];

    for (var i = 1; i < k; i++) {
        accumPath[i] <== accumPath[i-1] * pathResults[i];
        accumIndex[i] <== accumIndex[i-1] * indexResults[i];
    }

    verified <== accumPath[k-1] * accumIndex[k-1];
}

component main {public [merkleRoot, blockHash, blockHeight, expectedIndices]} = CPQCAggVerifier(2, 3, 8);
