shared_utils = import_module("../shared_utils/shared_utils.star")
static_files = import_module("../static_files/static_files.star")
constants = import_module("../package_io/constants.star")

CLICKHOUSE_SERVICE_NAME = "xatu-clickhouse"
SERVER_SERVICE_NAME = "xatu-server"
COLLECTOR_SERVICE_NAME = "xatu-collector"

CLICKHOUSE_HTTP_PORT_ID = "http"
CLICKHOUSE_HTTP_PORT_NUMBER = 8123
CLICKHOUSE_NATIVE_PORT_ID = "native"
CLICKHOUSE_NATIVE_PORT_NUMBER = 9000
SERVER_GRPC_PORT_ID = "grpc"
SERVER_GRPC_PORT_NUMBER = 8080
METRICS_PORT_NUMBER = 9090

CONFIG_MOUNT_DIRPATH = "/config"
CONFIG_FILENAME = "config.yaml"
CLICKHOUSE_CONFIG_MOUNT_DIRPATH = "/etc/clickhouse-server/config.d"
CLICKHOUSE_DATA_DIRPATH = "/var/lib/clickhouse"

NON_RELAY_MEV_ENDPOINTS = [
    constants.MOCK_MEV_TYPE,
    constants.BUILDOOR_MEV_TYPE,
]

EXECUTION_ETH_DERIVERS = [
    "block",
    "transaction",
    "logs",
    "erc20Transfers",
    "erc721Transfers",
]
EXECUTION_DEBUG_DERIVERS = [
    "balanceReads",
    "storageReads",
    "nonceReads",
    "fourByteCounts",
]
EXECUTION_TRACE_DERIVERS = [
    "traces",
    "contracts",
    "nativeTransfers",
    "addressAppearances",
    "balanceDiffs",
    "storageDiffs",
    "nonceDiffs",
]
EXECUTION_DERIVERS_BY_EL_TYPE = {
    constants.EL_TYPE.geth: EXECUTION_ETH_DERIVERS + EXECUTION_DEBUG_DERIVERS,
    constants.EL_TYPE.reth: EXECUTION_ETH_DERIVERS
    + EXECUTION_DEBUG_DERIVERS
    + EXECUTION_TRACE_DERIVERS,
    constants.EL_TYPE.erigon: EXECUTION_ETH_DERIVERS
    + EXECUTION_DEBUG_DERIVERS
    + EXECUTION_TRACE_DERIVERS,
    constants.EL_TYPE.nethermind: EXECUTION_ETH_DERIVERS + EXECUTION_TRACE_DERIVERS,
    constants.EL_TYPE.besu: EXECUTION_ETH_DERIVERS + EXECUTION_TRACE_DERIVERS,
}


def launch(
    plan,
    xatu_params,
    network_params,
    persistent,
    global_node_selectors,
    global_tolerations,
    port_publisher,
    additional_service_index,
):
    tolerations = shared_utils.get_tolerations(global_tolerations=global_tolerations)

    clickhouse_files = {
        CLICKHOUSE_CONFIG_MOUNT_DIRPATH: plan.upload_files(
            src=static_files.XATU_CLICKHOUSE_CONFIG_FILEPATH,
            name="xatu-clickhouse-config",
        ),
    }
    if persistent:
        clickhouse_files[CLICKHOUSE_DATA_DIRPATH] = Directory(
            persistent_key="data-{0}".format(CLICKHOUSE_SERVICE_NAME),
        )

    clickhouse = plan.add_service(
        CLICKHOUSE_SERVICE_NAME,
        ServiceConfig(
            image=xatu_params.clickhouse_image,
            ports={
                CLICKHOUSE_HTTP_PORT_ID: shared_utils.new_port_spec(
                    CLICKHOUSE_HTTP_PORT_NUMBER,
                    shared_utils.TCP_PROTOCOL,
                    shared_utils.HTTP_APPLICATION_PROTOCOL,
                ),
                CLICKHOUSE_NATIVE_PORT_ID: shared_utils.new_port_spec(
                    CLICKHOUSE_NATIVE_PORT_NUMBER,
                    shared_utils.TCP_PROTOCOL,
                ),
            },
            public_ports=shared_utils.get_additional_service_standard_public_port(
                port_publisher,
                CLICKHOUSE_HTTP_PORT_ID,
                additional_service_index,
                0,
            ),
            env_vars={"CLICKHOUSE_SKIP_USER_SETUP": "1"},
            files=clickhouse_files,
            ready_conditions=ReadyCondition(
                recipe=GetHttpRequestRecipe(
                    port_id=CLICKHOUSE_HTTP_PORT_ID,
                    endpoint="/ping",
                ),
                field="code",
                assertion="==",
                target_value=200,
                timeout="2m",
            ),
            node_selectors=global_node_selectors,
            tolerations=tolerations,
        ),
    )

    dsn = "clickhouse://default:@{0}:{1}/{2}".format(
        clickhouse.name, CLICKHOUSE_NATIVE_PORT_NUMBER, network_params.network
    )

    add_xatu_service(
        plan,
        SERVER_SERVICE_NAME,
        xatu_params.image,
        {
            "MetricsPort": METRICS_PORT_NUMBER,
            "ClickHouseDSN": dsn,
            "ServerPort": SERVER_GRPC_PORT_NUMBER,
        },
        {
            SERVER_GRPC_PORT_ID: shared_utils.new_port_spec(
                SERVER_GRPC_PORT_NUMBER,
                shared_utils.TCP_PROTOCOL,
                wait="5m",
            ),
        },
        shared_utils.get_additional_service_standard_public_port(
            port_publisher,
            SERVER_GRPC_PORT_ID,
            additional_service_index,
            1,
        ),
        global_node_selectors,
        tolerations,
    )

    return struct(
        clickhouse_host=clickhouse.name,
        clickhouse_http_port=CLICKHOUSE_HTTP_PORT_NUMBER,
        database=network_params.network,
        dsn=dsn,
    )


def launch_collector(
    plan,
    xatu,
    xatu_params,
    network_params,
    network_id,
    participants,
    mev_endpoints,
    mev_endpoint_names,
    global_node_selectors,
    global_tolerations,
):
    started = [
        p for p in participants if p.cl_context != None and p.cl_context.enr != ""
    ]
    if len(started) == 0:
        started = [p for p in participants if p.cl_context != None]
    participant = started[0]

    template_data = {
        "MetricsPort": METRICS_PORT_NUMBER,
        "ClickHouseDSN": xatu.dsn,
        "NetworkName": network_params.network,
        "NetworkID": network_id,
        "BeaconNodeAddress": participant.cl_context.beacon_http_url,
        "Cannon": xatu_params.cannon_enabled,
    }
    image = xatu_params.image

    if (
        xatu_params.cannon_enabled
        and xatu_params.cannon_el_enabled
        and participant.el_context != None
    ):
        template_data["ExecutionNodeAddress"] = "http://{0}:{1}".format(
            participant.el_context.dns_name, participant.el_context.rpc_port_num
        )
        template_data["ExecutionDerivers"] = EXECUTION_DERIVERS_BY_EL_TYPE.get(
            participant.el_type, EXECUTION_ETH_DERIVERS
        )
        image = xatu_params.cannon_el_image

    if xatu_params.mimicry_enabled:
        template_data["MimicryNodeRecords"] = [
            p.el_context.enode
            for p in participants
            if p.el_context != None and p.el_context.enode != ""
        ]

    if xatu_params.discovery_enabled:
        boot_nodes = []
        for p in participants:
            if p.cl_context != None and p.cl_context.enr != "":
                boot_nodes.append(p.cl_context.enr)
            if p.el_context != None and p.el_context.enr != "":
                boot_nodes.append(p.el_context.enr)
        template_data["DiscoveryBootNodes"] = boot_nodes

    if xatu_params.relay_monitor_enabled:
        template_data["Relays"] = [
            {"Name": name, "URL": url}
            for name, url in zip(mev_endpoint_names, mev_endpoints)
            if name not in NON_RELAY_MEV_ENDPOINTS
        ]

    if not (
        xatu_params.cannon_enabled
        or template_data.get("MimicryNodeRecords")
        or template_data.get("DiscoveryBootNodes")
        or template_data.get("Relays")
    ):
        return

    add_xatu_service(
        plan,
        COLLECTOR_SERVICE_NAME,
        image,
        template_data,
        {},
        {},
        global_node_selectors,
        shared_utils.get_tolerations(global_tolerations=global_tolerations),
    )


def get_metrics_jobs(xatu_params, mev_enabled):
    names = [SERVER_SERVICE_NAME]
    if (
        xatu_params.cannon_enabled
        or xatu_params.mimicry_enabled
        or xatu_params.discovery_enabled
        or (xatu_params.relay_monitor_enabled and mev_enabled)
    ):
        names.append(COLLECTOR_SERVICE_NAME)

    return [
        {
            "Name": name,
            "Endpoint": "{0}:{1}".format(name, METRICS_PORT_NUMBER),
            "MetricsPath": "/metrics",
            "Labels": {"service": name},
            "ScrapeInterval": "15s",
        }
        for name in names
    ]


def add_xatu_service(
    plan,
    service_name,
    image,
    template_data,
    ports,
    public_ports,
    node_selectors,
    tolerations,
):
    config_name = "{0}-{1}".format(service_name, CONFIG_FILENAME)
    config = plan.render_templates(
        {
            config_name: shared_utils.new_template_and_data(
                read_file(static_files.XATU_CONFIG_TEMPLATE_FILEPATH),
                template_data,
            ),
        },
        config_name,
    )

    ports[constants.METRICS_PORT_ID] = shared_utils.new_port_spec(
        METRICS_PORT_NUMBER,
        shared_utils.TCP_PROTOCOL,
        shared_utils.HTTP_APPLICATION_PROTOCOL,
        wait=None,
    )

    plan.add_service(
        service_name,
        ServiceConfig(
            image=image,
            ports=ports,
            public_ports=public_ports,
            files={CONFIG_MOUNT_DIRPATH: config},
            cmd=[
                "run",
                "--config",
                shared_utils.path_join(CONFIG_MOUNT_DIRPATH, config_name),
            ],
            node_selectors=node_selectors,
            tolerations=tolerations,
        ),
    )
