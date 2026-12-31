EL_TYPE = struct(
    geth="geth",
    erigon="erigon",
    nethermind="nethermind",
    besu="besu",
    reth="reth",
    reth_builder="reth-builder",
    ethereumjs="ethereumjs",
    nimbus="nimbus",
    ethrex="ethrex",
    none="none",
)

CL_TYPE = struct(
    lighthouse="lighthouse",
    teku="teku",
    nimbus="nimbus",
    prysm="prysm",
    lodestar="lodestar",
    grandine="grandine",
    consensoor="consensoor",
    caplin="caplin",
    silver="silver",
    ethlambda="ethlambda",
)

VC_TYPE = struct(
    lighthouse="lighthouse",
    lodestar="lodestar",
    nimbus="nimbus",
    prysm="prysm",
    teku="teku",
    vero="vero",
    grandine="grandine",
    consensoor="consensoor",
    ethlambda="ethlambda",
    silver="silver",
)

REMOTE_SIGNER_TYPE = struct(web3signer="web3signer")

GLOBAL_LOG_LEVEL = struct(
    info="info",
    error="error",
    warn="warn",
    debug="debug",
    trace="trace",
    custom="custom",
)

CLIENT_TYPES = struct(
    el="execution",
    cl="beacon",
    validator="validator",
    remote_signer="remote-signer",
)

TCP_DISCOVERY_PORT_ID = "tcp-discovery"
UDP_DISCOVERY_PORT_ID = "udp-discovery"
QUIC_DISCOVERY_PORT_ID = "quic-discovery"
RPC_PORT_ID = "rpc"
WS_RPC_PORT_ID = "ws-rpc"
WS_PORT_ID = "ws"
HTTP_PORT_ID = "http"
TORRENT_PORT_ID = "torrent"
PROFILING_PORT_ID = "profiling"
VALIDATOR_HTTP_PORT_ID = "http-validator"
METRICS_PORT_ID = "metrics"
ENGINE_RPC_PORT_ID = "engine-rpc"
ENGINE_WS_PORT_ID = "engine-ws"
DEBUG_PORT_ID = "debug"
ADMIN_PORT_ID = "admin"
RBUILDER_PORT_ID = "rbuilder-rpc"
RBUILDER_METRICS_PORT_ID = "rbuilder-metric"
LITTLE_BIGTABLE_PORT_ID = "littlebigtable"
VALIDATOR_GRPC_PORT_ID = "grpc"

VALIDATING_REWARDS_ACCOUNT = "0x8943545177806ED17B9F23F0a21ee5948eCaa776"
MAX_ENR_ENTRIES = 20
MAX_ENODE_ENTRIES = 20
MIN_PEERS = 0
GENESIS_VALIDATORS_ROOT_PLACEHOLDER = "GENESIS_VALIDATORS_ROOT_PLACEHOLDER"

ARCHIVE_MODE = True

GENESIS_DATA_MOUNTPOINT_ON_CLIENTS = "/network-configs"
GENESIS_CONFIG_MOUNT_PATH_ON_CONTAINER = GENESIS_DATA_MOUNTPOINT_ON_CLIENTS
GENESIS_JSON_MOUNT_PATH_ON_CONTAINER = (
    GENESIS_CONFIG_MOUNT_PATH_ON_CONTAINER + "/genesis.json"
)

VALIDATOR_KEYS_DIRPATH_ON_SERVICE_CONTAINER = "/validator-keys"

JWT_MOUNTPOINT_ON_CLIENTS = "/jwt"
JWT_MOUNT_PATH_ON_CONTAINER = JWT_MOUNTPOINT_ON_CLIENTS + "/jwtsecret"

NODE_KEY_MOUNTPOINT_ON_CLIENTS = "/peerdas-node-keys"

KEYMANAGER_MOUNT_PATH_ON_CLIENTS = "/keymanager"
KEYMANAGER_MOUNT_PATH_ON_CONTAINER = (
    KEYMANAGER_MOUNT_PATH_ON_CLIENTS + "/keymanager.txt"
)

MOCK_MEV_TYPE = "mock"
FLASHBOTS_MEV_TYPE = "flashbots"
MEV_RS_MEV_TYPE = "mev-rs"
COMMIT_BOOST_MEV_TYPE = "commit-boost"
HELIX_MEV_TYPE = "helix"
BUILDOOR_MEV_TYPE = "buildoor"
BUILDOOR_SERVICE_NAME = "buildoor"
BUILDOOR_API_PORT = 8080
DEFAULT_DORA_IMAGE = "ethpandaops/dora:master"
# Defaults on Izar until Dora and the genesis generator release their Izar support
DEFAULT_DORA_IZAR_IMAGE = "ethpandaops/dora:pk910-izar-v1.7.0-latest"
DEFAULT_ETHEREUM_GENESIS_GENERATOR_IZAR_IMAGE = (
    "ghcr.io/ethpandaops/ethereum-genesis-generator:orb-devnet-2"
)
DEFAULT_NETWORK_ID = "3151908"
# Ranges of the keys that are built at launch
DEFAULT_XMSS_LEAVES = "0:16383"
DEFAULT_VRF_SLOTS = "0:16383"
# The published keys of DEFAULT_MNEMONIC on DEFAULT_NETWORK_ID, of generation 0 (ERC-8517)
PUBLISHED_PQ_KEYS = struct(
    dir_url="https://pq-keys.ethpandaops.io/public/v5/kurtosis/65536",
    name="04b1a557269e5e1b-3151908-validator-g0",
    count=65536,
    xmss_leaves="0:1048575",
    vrf_slots="0:2097151",
)
DEFAULT_CHECKPOINTZ_IMAGE = "ethpandaops/checkpointz:latest"
DEFAULT_SPAMOOR_IMAGE = "ethpandaops/spamoor:master"
DEFAULT_DISRUPTOOR_IMAGE = "ethpandaops/disruptoor:latest"
DEFAULT_SLASHOOR_IMAGE = "ethpandaops/slashoor:latest"
DEFAULT_ASSERTOOR_IMAGE = "ethpandaops/assertoor:master"
DEFAULT_SNOOPER_IMAGE = "ethpandaops/rpc-snooper:latest"
DEFAULT_BOOTNODOOR_IMAGE = "ethpandaops/bootnodoor:latest"
DEFAULT_WEAVER_IMAGE = "otel/weaver:v0.28.0"
DEFAULT_WEAVER_REGISTRY = "https://github.com/ethDreamer/pq-measurement-spec.git@fbd01887e8869c4a4c8415082b25b15324648a5e[registry]"
WEAVER_SERVICE_NAME = "weaver"
WEAVER_OTLP_GRPC_PORT = 4317
WEAVER_ADMIN_PORT = 4320
XATU_SENTRY_OTLP_GRPC_PORT = 4317
TELEMETRY_EVENT_FAMILIES = [
    "pq",
    "cl",
    "orbit",
    "cl-attestation",
    "cl-ptc",
    "bandwidth",
]
# The only family that validator clients export
TELEMETRY_VC_EVENT_FAMILY = "orbit"
TELEMETRY_RECEIVER = struct(weaver="weaver", xatu_sentry="xatu_sentry")
TELEMETRY_EVENTS_CL_TYPES = [
    CL_TYPE.ethlambda,
    CL_TYPE.grandine,
    CL_TYPE.lighthouse,
    CL_TYPE.lodestar,
    CL_TYPE.nimbus,
    CL_TYPE.prysm,
    CL_TYPE.silver,
    CL_TYPE.teku,
]
TELEMETRY_EVENTS_VC_TYPES = [
    VC_TYPE.ethlambda,
    VC_TYPE.lighthouse,
    VC_TYPE.lodestar,
    VC_TYPE.silver,
]
DEFAULT_ETHEREUM_GENESIS_GENERATOR_IMAGE = (
    "ethpandaops/ethereum-genesis-generator:6.2.13"
)
DEFAULT_STATE_ACTOR_IMAGES = {
    el_type: "ghcr.io/ethereum/state-actor-{0}:main".format(el_type)
    for el_type in ["geth", "reth", "besu", "nethermind", "ethrex", "erigon", "nimbus"]
}
DEFAULT_YQ_IMAGE = "linuxserver/yq"
DEFAULT_FLASHBOTS_RELAY_IMAGE = "ethpandaops/mev-boost-relay:main"
DEFAULT_FLASHBOTS_BUILDER_IMAGE = "ethpandaops/reth-rbuilder:develop"
DEFAULT_FLASHBOTS_MEV_BOOST_IMAGE = "ethpandaops/mev-boost:develop"
DEFAULT_MEV_RS_IMAGE = "ethpandaops/mev-rs:main"
DEFAULT_MEV_RS_IMAGE_MINIMAL = "ethpandaops/mev-rs:main-minimal"
DEFAULT_COMMIT_BOOST_MEV_BOOST_IMAGE = "ghcr.io/commit-boost/pbs:latest"
DEFAULT_MOCK_MEV_IMAGE = "ethpandaops/rustic-builder:main"
DEFAULT_BUILDOOR_IMAGE = "ethpandaops/buildoor:main"
DEFAULT_TRUEBLOCKS_IMAGE = "ethpandaops/trueblocks:v5.9.3"
DEFAULT_HELIX_RELAY_IMAGE = "ghcr.io/gattaca-com/helix-relay:main"
DEFAULT_ZKBOOST_IMAGE = "ghcr.io/eth-act/zkboost/zkboost:latest"
DEFAULT_MEV_PUBKEY = "0xa55c1285d84ba83a5ad26420cd5ad3091e49c55a813eee651cd467db38a8c8e63192f47955e9376f6b42f6d190571cb5"
DEFAULT_MEV_SECRET_KEY = (
    "0x607a11b45a7219cc61a3d9c5fd08c7eebd602a6a19a977f8d3771d5711a550f2"
)
MEV_BOOST_SERVICE_NAME_PREFIX = "mev-boost"
COMMIT_BOOST_SERVICE_NAME_PREFIX = "commit-boost"
MEV_BOOST_PORT = 18550
DEFAULT_MNEMONIC = "giant issue aisle success illegal bike spike question tent bar rely arctic volcano long crawl hungry vocal artwork sniff fantasy very lucky have athlete"
DEFAULT_BUILDER_MNEMONIC = "baby envelope toddler valid pottery buddy cash spare such hedgehog ring ramp item seminar rely select advance knife cruel cereal left father model tissue"

PRIVATE_IP_ADDRESS_PLACEHOLDER = "KURTOSIS_IP_ADDR_PLACEHOLDER"

GENESIS_FORK_VERSION = "0x10000038"
ALTAIR_FORK_VERSION = "0x20000038"
BELLATRIX_FORK_VERSION = "0x30000038"
CAPELLA_FORK_VERSION = "0x40000038"
DENEB_FORK_VERSION = "0x50000038"
ELECTRA_FORK_VERSION = "0x60000038"
FULU_FORK_VERSION = "0x70000038"
GLOAS_FORK_VERSION = "0x80000038"
HEZE_FORK_VERSION = "0x90000038"
IZAR_FORK_VERSION = "0xa0000038"

FAR_FUTURE_EPOCH = 18446744073709551615

MAX_LABEL_LENGTH = 63

CONTAINER_REGISTRY = struct(
    dockerhub="/",
    ghcr="ghcr.io",
    gcr="gcr.io",
)

NETWORK_NAME = struct(
    mainnet="mainnet",
    sepolia="sepolia",
    hoodi="hoodi",
    ephemery="ephemery",
    kurtosis="kurtosis",
    verkle="verkle",
    shadowfork="shadowfork",
    remote_enclave="kt-",
)

PUBLIC_NETWORKS = (
    "mainnet",
    "sepolia",
    "hoodi",
)

NETWORK_ID = {
    "mainnet": "1",
    "sepolia": "11155111",
    "hoodi": "560048",
}

# Index of every ethpandaops devnet (name -> repository, path, branch),
# published by github.com/ethpandaops/cartographoor
CARTOGRAPHOOR_NETWORKS_URL = "https://ethpandaops-platform-production-cartographoor.ams3.cdn.digitaloceanspaces.com/networks.json"

CHECKPOINT_SYNC_URL = {
    "mainnet": "https://beaconstate.info",
    "ephemery": "https://checkpoint-sync.ephemery.ethpandaops.io/",
    "sepolia": "https://checkpoint-sync.sepolia.ethpandaops.io/",
    "hoodi": "https://checkpoint-sync.hoodi.ethpandaops.io/",
}

GENESIS_VALIDATORS_ROOT = {
    "mainnet": "0x4b363db94e286120d76eb905340fdd4e54bfe9f06bf33ff6cf5ad27f511bfe95",
    "sepolia": "0xd8ea171f3c94aea21ebc42a1ed61052acf3f9209c00e4efbaaddac09ed9b8078",
    "hoodi": "0x212f13fc4df078b6cb7db228f1c8307566dcecf900867401a92023d7ba99cb5f",
}

DEPOSIT_CONTRACT_ADDRESS = {
    "mainnet": "0x00000000219ab540356cBB839Cbe05303d7705Fa",
    "sepolia": "0x7f02C3E3c98b133055B8B348B2Ac625669Ed295D",
    "ephemery": "0x00000000219ab540356cBB839Cbe05303d7705Fa",
    "hoodi": "0x00000000219ab540356cBB839Cbe05303d7705Fa",
}

GENESIS_TIME = {
    "mainnet": 1606824023,
    "sepolia": 1655733600,
    "hoodi": 1742213400,
}

VOLUME_SIZE = {
    "mainnet": {
        "geth_volume_size": 1000000,  # 1TB
        "erigon_volume_size": 3000000,  # 3TB
        "nethermind_volume_size": 1000000,  # 1TB
        "besu_volume_size": 1000000,  # 1TB
        "reth_volume_size": 3000000,  # 3TB
        "reth_builder_volume_size": 3000000,  # 3TB
        "ethereumjs_volume_size": 1000000,  # 1TB
        "nimbus_eth1_volume_size": 1000000,  # 1TB
        "prysm_volume_size": 500000,  # 500GB
        "lighthouse_volume_size": 500000,  # 500GB
        "silver_volume_size": 500000,  # 500GB
        "ethlambda_volume_size": 500000,  # 500GB
        "teku_volume_size": 500000,  # 500GB
        "nimbus_volume_size": 500000,  # 500GB
        "lodestar_volume_size": 500000,  # 500GB
        "grandine_volume_size": 500000,  # 500GB
        "ethrex_volume_size": 500000,  # 500GB
    },
    "sepolia": {
        "geth_volume_size": 300000,  # 300GB
        "erigon_volume_size": 500000,  # 500GB
        "nethermind_volume_size": 300000,  # 300GB
        "besu_volume_size": 300000,  # 300GB
        "reth_volume_size": 500000,  # 500GB
        "reth_builder_volume_size": 500000,  # 500GB
        "ethereumjs_volume_size": 300000,  # 300GB
        "nimbus_eth1_volume_size": 300000,  # 300GB
        "prysm_volume_size": 150000,  # 150GB
        "lighthouse_volume_size": 150000,  # 150GB
        "silver_volume_size": 150000,  # 150GB
        "ethlambda_volume_size": 150000,  # 150GB
        "teku_volume_size": 150000,  # 150GB
        "nimbus_volume_size": 150000,  # 150GB
        "lodestar_volume_size": 150000,  # 150GB
        "grandine_volume_size": 150000,  # 150GB
        "ethrex_volume_size": 150000,  # 150GB
    },
    "devnets": {
        "geth_volume_size": 100000,  # 100GB
        "erigon_volume_size": 200000,  # 200GB
        "nethermind_volume_size": 100000,  # 100GB
        "besu_volume_size": 100000,  # 100GB
        "reth_volume_size": 200000,  # 200GB
        "reth_builder_volume_size": 200000,  # 200GB
        "ethereumjs_volume_size": 100000,  # 100GB
        "nimbus_eth1_volume_size": 100000,  # 100GB
        "prysm_volume_size": 100000,  # 100GB
        "lighthouse_volume_size": 100000,  # 100GB
        "silver_volume_size": 100000,  # 100GB
        "ethlambda_volume_size": 100000,  # 100GB
        "teku_volume_size": 100000,  # 100GB
        "nimbus_volume_size": 100000,  # 100GB
        "lodestar_volume_size": 100000,  # 100GB
        "grandine_volume_size": 100000,  # 100GB
        "ethrex_volume_size": 100000,  # 100GB
    },
    "ephemery": {
        "geth_volume_size": 5000,  # 5GB
        "erigon_volume_size": 3000,  # 3GB
        "nethermind_volume_size": 3000,  # 3GB
        "besu_volume_size": 3000,  # 3GB
        "reth_volume_size": 3000,  # 3GB
        "reth_builder_volume_size": 3000,  # 3GB
        "ethereumjs_volume_size": 3000,  # 3GB
        "nimbus_eth1_volume_size": 3000,  # 3GB
        "prysm_volume_size": 1000,  # 1GB
        "lighthouse_volume_size": 1000,  # 1GB
        "silver_volume_size": 1000,  # 1GB
        "ethlambda_volume_size": 1000,  # 1GB
        "teku_volume_size": 1000,  # 1GB
        "nimbus_volume_size": 1000,  # 1GB
        "lodestar_volume_size": 1000,  # 1GB
        "grandine_volume_size": 1000,  # 1GB
        "ethrex_volume_size": 1000,  # 1GB
    },
    "kurtosis": {
        "geth_volume_size": 5000,  # 5GB
        "erigon_volume_size": 3000,  # 3GB
        "nethermind_volume_size": 3000,  # 3GB
        "besu_volume_size": 3000,  # 3GB
        "reth_volume_size": 3000,  # 3GB
        "reth_builder_volume_size": 3000,  # 3GB
        "ethereumjs_volume_size": 3000,  # 3GB
        "nimbus_eth1_volume_size": 3000,  # 3GB
        "prysm_volume_size": 1000,  # 1GB
        "lighthouse_volume_size": 1000,  # 1GB
        "silver_volume_size": 1000,  # 1GB
        "ethlambda_volume_size": 1000,  # 1GB
        "teku_volume_size": 1000,  # 1GB
        "nimbus_volume_size": 1000,  # 1GB
        "lodestar_volume_size": 1000,  # 1GB
        "grandine_volume_size": 1000,  # 1GB
        "ethrex_volume_size": 1000,  # 1GB
    },
    "hoodi": {
        "geth_volume_size": 100000,  # 100GB
        "erigon_volume_size": 200000,  # 200GB
        "nethermind_volume_size": 100000,  # 100GB
        "besu_volume_size": 100000,  # 100GB
        "reth_volume_size": 300000,  # 300GB
        "reth_builder_volume_size": 300000,  # 300GB
        "ethereumjs_volume_size": 100000,  # 100GB
        "nimbus_eth1_volume_size": 100000,  # 100GB
        "prysm_volume_size": 100000,  # 100GB
        "lighthouse_volume_size": 100000,  # 100GB
        "silver_volume_size": 100000,  # 100GB
        "ethlambda_volume_size": 100000,  # 100GB
        "teku_volume_size": 100000,  # 100GB
        "nimbus_volume_size": 100000,  # 100GB
        "lodestar_volume_size": 100000,  # 100GB
        "grandine_volume_size": 100000,  # 100GB
        "ethrex_volume_size": 100000,  # 100GB
    },
}
# Language mapping for client implementations
CLIENT_LANGUAGES = {
    # Execution Layer (EL) clients
    "geth": "go",
    "erigon": "go",
    "nethermind": "csharp",
    "besu": "java",
    "reth": "rust",
    "reth-builder": "rust",
    "ethereumjs": "javascript",
    "nimbus": "nim",
    # Consensus Layer (CL) clients
    "lighthouse": "rust",
    "teku": "java",
    "prysm": "go",
    "lodestar": "typescript",
    "grandine": "rust",
    # Validator Clients (VC) - inherit from CL clients
    "vero": "python",
    # Remote Signers
    "web3signer": "java",
}

# Label key constant for client language
CLIENT_LANGUAGE_LABEL_KEY = "ethereum-package.client-language"

# Label key constant for node index
NODE_INDEX_LABEL_KEY = "ethereum-package.node-index"

VOLUME_SIZE["mainnet-shadowfork"] = VOLUME_SIZE["mainnet"]
VOLUME_SIZE["sepolia-shadowfork"] = VOLUME_SIZE["sepolia"]
VOLUME_SIZE["hoodi-shadowfork"] = VOLUME_SIZE["hoodi"]

XATU_SERVER_ADDR = "xatu-server:8080"
