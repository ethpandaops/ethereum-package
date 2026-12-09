#!/bin/bash
# Turns the EL genesis.json made by the genesis generator into state-actor input.
#
# state-actor writes its own genesis block and only takes entities from a spec,
# so the genesis alloc (prefunded accounts, well-known contracts, additional
# preloaded contracts) is converted into spec entities and merged with the
# user's spec. The system contracts state-actor writes itself for the genesis
# fork are left out.
#
# Usage: prepare_input.sh <genesis.json> <user-spec.json> <fork> <output dir>
# fork is the state-actor --fork value: prague, osaka or amsterdam.
# Writes to the output dir:
#   spec.json    state-actor --spec file
#   args         genesis header flags for state-actor
#   header.json  the genesis block header state-actor writes, without stateRoot
set -euo pipefail

genesis=$1
user_spec=$2
fork=$3
out=$4
mkdir -p "$out"

# state-actor writes the canonical system contracts for every fork, and the
# EIP-8282 builder deposit and exit contracts for Amsterdam. It also writes
# the EIP-7997 factory for Amsterdam, unless the spec has an entity at its
# address, so the factory the genesis generator preloads stays in the spec.
written_by_state_actor='[
  "0x00000000219ab540356cbb839cbe05303d7705fa",
  "0x000f3df6d732807ef1319fb7b8bb8522d0beac02",
  "0x0000f90827f1c53a10cb7a02335b175320002935",
  "0x00000961ef480eb55e80d19ad83579a64c007002",
  "0x0000bbddc7ce488642fb579f8b00f3a590007251"
]'
if [ "$fork" = amsterdam ]; then
  written_by_state_actor=$(jq -c '. + [
    "0x0000bff46984e3725691fa540a8c7589300d8282",
    "0x000064d678505ad48f8ccb093bc65613800e8282"
  ]' <<<"$written_by_state_actor")
fi

jq --slurpfile user "$user_spec" --argjson written_by_state_actor "$written_by_state_actor" '
  def to_int:
    if type == "number" then .
    elif test("^0[xX]") then .[2:] | ascii_downcase | explode
      | reduce .[] as $c (0; . * 16 + (if $c >= 97 then $c - 87 else $c - 48 end))
    else tonumber end;
  {
      entities: (
        [
          .alloc | to_entries[]
          | (.key | ascii_downcase | if startswith("0x") then . else "0x" + . end) as $address
          | select($written_by_state_actor | index($address) | not)
          | .value as $account
          | (($account.code // "") | if . == "" or . == "0x" then null else . end) as $code
          # state-actor rejects hex with leading zeros, such as 0x0a
          | (($account.balance // "0") | tostring
            | if test("^0[xX]") then "0x" + (.[2:] | sub("^0+(?=.)"; "")) else . end) as $balance
          | (($account.nonce // 0) | to_int) as $nonce
          | select($code != null or ($balance | to_int) > 0 or $nonce > 0)
          | {kind: (if $code == null then "eoa" else "contract" end), address: $address}
            + (if ($balance | to_int) > 0 then {balance: $balance} else {} end)
            + (if $nonce > 0 then {nonce: $nonce} else {} end)
            + (if $code == null then {} else {code: $code} end)
        ]
        + ($user[0].entities // [])
      )
    }
' "$genesis" >"$out/spec.json"

# state-actor writes its system contracts without storage too, so this covers
# them as well, such as the EIP-8282 exit contract's inhibitor slot.
dropped_storage=$(jq -r '
  .alloc | to_entries[]
  | select((.value.storage // {}) | length > 0)
  | .key | ascii_downcase | if startswith("0x") then . else "0x" + . end
' "$genesis")
if [ -n "$dropped_storage" ]; then
  echo "WARNING: state-actor specs cannot set storage; genesis storage is dropped for:"
  echo "$dropped_storage"
fi

chain_id=$(jq -r '.config.chainId' "$genesis")
timestamp=$(jq -r '.timestamp' "$genesis")
gas_limit=$(jq -r '.gasLimit' "$genesis")
extra_data=$(jq -r 'if (.extraData // "") == "" then "0x" else .extraData end' "$genesis")
args="--chain-id=$chain_id --timestamp=$((timestamp)) --gas-limit=$((gas_limit))"
if [ "$extra_data" != "0x" ]; then
  args="$args --extra-data=$extra_data"
fi
echo -n "$args" >"$out/args"

# The header state-actor writes (internal/genesisheader.Build): no difficulty,
# nonce or mix hash, the initial 1 gwei base fee, and the empty roots of a
# block without transactions, withdrawals or requests. Amsterdam adds the
# empty block access list hash (EIP-7928) and slot number 0 (EIP-7843).
# eth-genesis-state-generator hashes it, so the CL genesis points at the block
# state-actor wrote.
empty_trie=0x56e81f171bcc55a6ff8345e692c0f86e5b48e01b996cadc001622fb5e363b421
zero_hash=0x0000000000000000000000000000000000000000000000000000000000000000
jq -n \
  --arg fork "$fork" \
  --arg timestamp "$(printf '0x%x' "$((timestamp))")" \
  --arg gas_limit "$(printf '0x%x' "$((gas_limit))")" \
  --arg extra_data "$extra_data" \
  --arg empty_trie "$empty_trie" \
  --arg zero_hash "$zero_hash" \
  '{
    parentHash: $zero_hash,
    sha3Uncles: "0x1dcc4de8dec75d7aab85b567b6ccd41ad312451b948a7413f0a142fd40d49347",
    miner: "0x0000000000000000000000000000000000000000",
    transactionsRoot: $empty_trie,
    receiptsRoot: $empty_trie,
    logsBloom: ("0x" + ("00" * 256)),
    difficulty: "0x0",
    number: "0x0",
    gasLimit: $gas_limit,
    gasUsed: "0x0",
    timestamp: $timestamp,
    extraData: $extra_data,
    mixHash: $zero_hash,
    nonce: "0x0000000000000000",
    baseFeePerGas: "0x3b9aca00",
    withdrawalsRoot: $empty_trie,
    blobGasUsed: "0x0",
    excessBlobGas: "0x0",
    parentBeaconBlockRoot: $zero_hash,
    requestsHash: "0xe3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
    transactions: [],
    uncles: [],
    withdrawals: []
  }
  + if $fork == "amsterdam" then {
      blockAccessListHash: "0x1dcc4de8dec75d7aab85b567b6ccd41ad312451b948a7413f0a142fd40d49347",
      slotNumber: "0x0"
    } else {} end' >"$out/header.json"

echo "state-actor args: $args"
echo "state-actor spec entities: $(jq '.entities | length' "$out/spec.json")"
