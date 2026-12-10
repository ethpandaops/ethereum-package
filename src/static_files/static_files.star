# The path on the module container where static files are housed
STATIC_FILES_DIRPATH = "/static_files"

# EL_CL Genesis config
EL_CL_GENESIS_GENERATION_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + "/genesis-generation-config/el-cl/values.env.tmpl"
)
EL_CL_GENESIS_ADDITIONAL_CONTRACTS_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH
    + "/genesis-generation-config/el-cl/additional-contracts.json.tmpl"
)

# state-actor input and chain config scripts
STATE_ACTOR_SCRIPTS_DIRPATH = STATIC_FILES_DIRPATH + "/state-actor"

# EL Forkmon config
FORKMON_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + "/forkmon-config/config.toml.tmpl"
)

NGINX_CONFIG_FILEPATH = STATIC_FILES_DIRPATH + "/nginx-config/index.html"
NGINX_ENR_FILEPATH = STATIC_FILES_DIRPATH + "/nginx-config/enr.txt.tmpl"
NGINX_ENR_LIST_FILEPATH = STATIC_FILES_DIRPATH + "/nginx-config/enr_list.txt.tmpl"
NGINX_ENODE_FILEPATH = STATIC_FILES_DIRPATH + "/nginx-config/enode.txt.tmpl"
NGINX_EL_ENR_LIST_FILEPATH = STATIC_FILES_DIRPATH + "/nginx-config/el_enr_list.txt.tmpl"

# Devnet network-configs fetcher (cartographoor lookup + GitHub download)
FETCH_DEVNET_NETWORK_CONFIGS_SCRIPT_FILEPATH = (
    STATIC_FILES_DIRPATH + "/devnet-config/fetch_network_configs.sh"
)

DORA_CONFIG_TEMPLATE_FILEPATH = STATIC_FILES_DIRPATH + "/dora-config/config.yaml.tmpl"
DUGTRIO_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + "/dugtrio-config/config.yaml.tmpl"
)
CHECKPOINTZ_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + "/checkpointz-config/config.yaml.tmpl"
)
ERPC_CONFIG_TEMPLATE_FILEPATH = STATIC_FILES_DIRPATH + "/erpc-config/erpc.yaml.tmpl"
FORKY_CONFIG_TEMPLATE_FILEPATH = STATIC_FILES_DIRPATH + "/forky-config/config.yaml.tmpl"
TRACOOR_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + "/tracoor-config/config.yaml.tmpl"
)
SILVER_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + "/silver-config/silver.toml.tmpl"
)

# assertoor config
ASSERTOOR_CONFIG_DIRPATH = "/assertoor-config"
ASSERTOOR_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + ASSERTOOR_CONFIG_DIRPATH + "/config.yaml.tmpl"
)
ASSERTOOR_TESTS_CONFIG_DIRPATH = (
    STATIC_FILES_DIRPATH + ASSERTOOR_CONFIG_DIRPATH + "/tests"
)

# spamoor config
SPAMOOR_CONFIG_DIRPATH = "/spamoor-config"
SPAMOOR_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + SPAMOOR_CONFIG_DIRPATH + "/startup-spammer.yaml.tmpl"
)
SPAMOOR_HOSTS_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + SPAMOOR_CONFIG_DIRPATH + "/rpc-hosts.txt.tmpl"
)

# slashoor config
SLASHOOR_CONFIG_DIRPATH = "/slashoor-config"
SLASHOOR_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + SLASHOOR_CONFIG_DIRPATH + "/config.yaml.tmpl"
)

# xatu config
XATU_CONFIG_DIRPATH = "/xatu-config"
XATU_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + XATU_CONFIG_DIRPATH + "/config.yaml.tmpl"
)
XATU_CLICKHOUSE_CONFIG_FILEPATH = (
    STATIC_FILES_DIRPATH + XATU_CONFIG_DIRPATH + "/clickhouse.xml"
)

# xatu-sentry config
XATU_SENTRY_CONFIG_DIRPATH = "/xatu-sentry-config"
XATU_SENTRY_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + XATU_SENTRY_CONFIG_DIRPATH + "/config.yaml.tmpl"
)

# Grafana config
GRAFANA_CONFIG_DIRPATH = "/grafana-config"
GRAFANA_DATASOURCE_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + GRAFANA_CONFIG_DIRPATH + "/templates/datasource.yml.tmpl"
)
GRAFANA_DASHBOARD_PROVIDERS_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH
    + GRAFANA_CONFIG_DIRPATH
    + "/templates/dashboard-providers.yml.tmpl"
)
GRAFANA_DASHBOARDS_CONFIG_DIRPATH = (
    STATIC_FILES_DIRPATH + GRAFANA_CONFIG_DIRPATH + "/dashboards"
)

# Tempo config
TEMPO_CONFIG_TEMPLATE_FILEPATH = STATIC_FILES_DIRPATH + "/tempo-config/tempo.yaml.tmpl"

JWT_PATH_FILEPATH = STATIC_FILES_DIRPATH + "/jwt/jwtsecret"
KEYMANAGER_PATH_FILEPATH = STATIC_FILES_DIRPATH + "/keymanager/keymanager.txt"

PEERDAS_NODE_KEY_FILEPATH = STATIC_FILES_DIRPATH + "/peerdas-node-keys/"

MEV_RS_MEV_BOOST_CONFIG_FILEPATH = (
    STATIC_FILES_DIRPATH + "/mev/mev-rs/mev_boost/config.toml.tmpl"
)
MEV_RS_MEV_RELAY_CONFIG_FILEPATH = (
    STATIC_FILES_DIRPATH + "/mev/mev-rs/mev_relay/config.toml.tmpl"
)
MEV_RS_MEV_BUILDER_CONFIG_FILEPATH = (
    STATIC_FILES_DIRPATH + "/mev/mev-rs/mev_builder/config.toml.tmpl"
)

FLASHBOTS_RBUILDER_CONFIG_FILEPATH = (
    STATIC_FILES_DIRPATH + "/mev/flashbots/mev_builder/config.toml.tmpl"
)

COMMIT_BOOST_CONFIG_FILEPATH = (
    STATIC_FILES_DIRPATH + "/mev/commit-boost/cb-config.toml.tmpl"
)

MEMPOOL_BRIDGE_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + "/mempool-bridge-config/config.yaml.tmpl"
)
HELIX_RELAY_CONFIG_FILEPATH = STATIC_FILES_DIRPATH + "/mev/helix/config.yaml.tmpl"

ZKBOOST_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + "/zkboost-config/config.toml.tmpl"
)

TRUEBLOCKS_CONFIG_TEMPLATE_FILEPATH = (
    STATIC_FILES_DIRPATH + "/trueblocks-config/trueBlocks.toml.tmpl"
)
