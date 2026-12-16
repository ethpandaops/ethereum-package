constants = import_module("../package_io/constants.star")

TCP_PROTOCOL = "TCP"
UDP_PROTOCOL = "UDP"
HTTP_APPLICATION_PROTOCOL = "http"
WS_APPLICATION_PROTOCOL = "ws"
NOT_PROVIDED_APPLICATION_PROTOCOL = ""
NOT_PROVIDED_WAIT = "not-provided-wait"
NOT_PROVIDED_HOST_IP = ""
PUBLIC_HOST_IP = "0.0.0.0"

MAX_PORTS_PER_CL_NODE = 7
MAX_PORTS_PER_EL_NODE = 7
MAX_PORTS_PER_VC_NODE = 3
MAX_PORTS_PER_REMOTE_SIGNER_NODE = 2
MAX_PORTS_PER_ADDITIONAL_SERVICE = 2
MAX_PORTS_PER_MEV_NODE = 2
MAX_PORTS_PER_OTHER_NODE = 1


def new_template_and_data(template, template_data_json):
    return struct(template=template, data=template_data_json)


def with_otel_env_vars(env_vars, otel_otlp_grpc_url, service_name):
    """Merge standard OTel SDK env vars in and append participant resource attrs."""
    if otel_otlp_grpc_url == None:
        return env_vars
    resource_attributes = "service.name={},service.namespace=ethereum-package".format(
        service_name
    )
    participant_resource_attributes = env_vars.get("OTEL_RESOURCE_ATTRIBUTES", "")
    if participant_resource_attributes != "":
        resource_attributes = "{},{}".format(
            resource_attributes,
            participant_resource_attributes,
        )
    merged = {
        "OTEL_EXPORTER_OTLP_ENDPOINT": otel_otlp_grpc_url,
        "OTEL_EXPORTER_OTLP_PROTOCOL": "grpc",
        "OTEL_SERVICE_NAME": service_name,
        "OTEL_RESOURCE_ATTRIBUTES": resource_attributes,
    }
    for k, v in env_vars.items():
        if k == "OTEL_RESOURCE_ATTRIBUTES":
            continue
        merged[k] = v
    return merged


def path_join(*args):
    joined_path = "/".join(args)
    return joined_path.replace("//", "/")


def path_base(path):
    split_path = path.split("/")
    return split_path[-1]


def new_port_spec(
    number,
    transport_protocol,
    application_protocol=NOT_PROVIDED_APPLICATION_PROTOCOL,
    wait=NOT_PROVIDED_WAIT,
    host_ip=NOT_PROVIDED_HOST_IP,
):
    kwargs = {
        "number": number,
        "transport_protocol": transport_protocol,
        "application_protocol": application_protocol,
    }
    if wait != NOT_PROVIDED_WAIT:
        kwargs["wait"] = wait
    if host_ip != NOT_PROVIDED_HOST_IP:
        kwargs["host_ip"] = host_ip
    return PortSpec(**kwargs)


def zfill_custom(value, width):
    return ("0" * (width - len(str(value)))) + str(value)


def get_pair_name(index, num_participants, cl_type, el_type):
    index_str = zfill_custom(index + 1, len(str(num_participants)))
    if el_type == constants.EL_TYPE.none:
        return "{0}-{1}".format(index_str, cl_type)
    return "{0}-{1}-{2}".format(index_str, cl_type, el_type)


def get_vc_full_name(index, num_participants, el_type, cl_type, vc_type):
    index_str = zfill_custom(index + 1, len(str(num_participants)))
    parts = [index_str]
    if el_type != constants.EL_TYPE.none:
        parts.append(el_type)
    parts.append(cl_type)
    if cl_type != vc_type:
        parts.append(vc_type)
    return "-".join(parts)


# Builds the service name for a per-participant buildoor instance, e.g.
# buildoor-lighthouse-geth-1. When a participant runs more than one buildoor
# (count > 1) a 1-based instance suffix is appended, e.g.
# buildoor-lighthouse-geth-1-2. Used by both the input parser (to wire the CL's
# builder endpoint) and main.star (to add the service), so they never drift.
def get_buildoor_service_name(prefix, cl_type, el_type, index_str, instance, count):
    base = "{0}-{1}-{2}-{3}".format(prefix, cl_type, el_type, index_str)
    if count <= 1:
        return base
    return "{0}-{1}".format(base, instance + 1)


def label_maker(
    client, client_type, image, connected_client, extra_labels, supernode=False
):
    # Extract sha256 hash if present
    sha256 = ""
    if "@sha256:" in image:
        sha256 = image.split("@sha256:")[-1][:8]

    # Create the labels dictionary
    labels = {
        "ethereum-package.client": client,
        "ethereum-package.client-type": client_type,
        "ethereum-package.client-image": ensure_alphanumeric_bounds(
            image.replace("/", "-").replace(":", "_").replace(".", "-").split("@")[0]
        ),  # drop the sha256 part of the image from the label
        "ethereum-package.sha256": sha256,
        "ethereum-package.connected-client": connected_client,
    }

    if supernode:
        labels["ethereum-package.supernode"] = str(supernode)

    # Automatically add client language label if client is known
    if client in constants.CLIENT_LANGUAGES:
        labels[constants.CLIENT_LANGUAGE_LABEL_KEY] = constants.CLIENT_LANGUAGES[client]

    # Add extra_labels to the labels dictionary
    labels.update(extra_labels)

    return labels


def get_devnet_enodes(plan, filename):
    enode_list = plan.run_sh(
        description="Getting devnet enodes",
        files={constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: filename},
        wait=None,
        run="grep -v '^[[:space:]]*$' /network-configs/enodes.txt | tr -d ' ' | tr '\n' ',' | sed 's/,$//'",
    )
    return enode_list.output


def get_devnet_el_enrs(plan, filename):
    enr_list = plan.run_sh(
        description="Getting devnet EL enrs",
        files={constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: filename},
        wait=None,
        run="grep -v '^[[:space:]]*$' /network-configs/el_enrs.txt | tr -d ' ' | tr '\n' ',' | sed 's/,$//'",
    )
    return enr_list.output


def get_devnet_el_bootnodes(plan, filename):
    # EL ENRs (discv5) plus enodes (discv4) in one list, for consumers like
    # bootnodoor that bridge both protocols; either file may be absent
    bootnode_list = plan.run_sh(
        description="Getting devnet EL bootnodes (enrs + enodes)",
        files={constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: filename},
        wait=None,
        run="cat /network-configs/el_enrs.txt /network-configs/enodes.txt 2>/dev/null | grep -v '^[[:space:]]*$' | tr -d ' ' | tr '\n' ',' | sed 's/,$//'",
    )
    return bootnode_list.output


def get_devnet_enrs_list(plan, filename):
    enr_list = plan.run_sh(
        description="Creating devnet enrs list",
        files={constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: filename},
        wait=None,
        run="grep -v '^[[:space:]]*$' /network-configs/bootstrap_nodes.txt | tr -d ' ' | tr '\n' ',' | sed 's/,$//'",
    )
    return enr_list.output


def read_genesis_timestamp_from_config(plan, filename):
    value = plan.run_sh(
        description="Reading genesis timestamp from config",
        files={constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: filename},
        wait=None,
        image=constants.DEFAULT_YQ_IMAGE,
        run="MIN_GENESIS_TIME=$(cat /network-configs/config.yaml | yq .MIN_GENESIS_TIME | tr -d '\n') && \
            GENESIS_DELAY=$(cat /network-configs/config.yaml | yq .GENESIS_DELAY | tr -d '\n') && \
            echo -n $((MIN_GENESIS_TIME + GENESIS_DELAY))",
    )
    return value.output


def read_genesis_network_id_from_config(plan, filename):
    value = plan.run_sh(
        description="Reading genesis network id from config",
        files={constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: filename},
        wait=None,
        image=constants.DEFAULT_YQ_IMAGE,
        run="cat /network-configs/config.yaml | yq .DEPOSIT_NETWORK_ID | tr -d '\n'",
    )
    return value.output


def get_network_name(network):
    network_name = network
    if (
        network != constants.NETWORK_NAME.kurtosis
        and network != constants.NETWORK_NAME.ephemery
        and constants.NETWORK_NAME.shadowfork not in network
        and network not in constants.PUBLIC_NETWORKS
    ):
        network_name = "devnets"

    if constants.NETWORK_NAME.shadowfork in network:
        network_name = network.split("-shadowfork")[0]

    return network_name


# this is a python procedure so that Kurtosis can do idempotent runs
# time.now() runs everytime bringing non determinism
# note that the timestamp it returns is a string
def get_final_genesis_timestamp(plan, padding):
    result = plan.run_sh(
        description="Getting final genesis timestamp",
        name="read-genesis-timestamp",
        run="echo -n $(($(date +%s) + " + str(padding) + "))",
        store=[StoreSpec(src="/tmp", name="final-genesis-timestamp")],
    )
    return result.output


# Returns the GitHub metadata locator for devnet names following the
# <category>-devnet-N / <category>-{hsf,gsf,ssf}-N convention, None otherwise.
def calculate_devnet_url(network, repo):
    sf_suffix_mapping = {"hsf": "-hsf-", "gsf": "-gsf-", "ssf": "-ssf-"}
    shadowfork = "sf-" in network
    network_parts = None

    if shadowfork:
        for suffix, delimiter in sf_suffix_mapping.items():
            if delimiter in network:
                network_parts = network.split(delimiter, 1)
                network_type = suffix
    else:
        network_parts = network.split("-devnet-", 1)
        network_type = "devnet"

    if network_parts == None or len(network_parts) < 2:
        return None

    devnet_name, devnet_number = network_parts[0], network_parts[1]
    devnet_category = devnet_name.split("-")[0]
    devnet_subname = (
        devnet_name.split("-")[1] + "-" if len(devnet_name.split("-")) > 1 else ""
    )

    return "github.com/{0}/{1}-devnets/network-configs/{2}{3}-{4}/metadata".format(
        repo, devnet_category, devnet_subname, network_type, devnet_number
    )


def get_client_names(participant, index, participant_contexts, participant_configs):
    index_str = zfill_custom(index + 1, len(str(len(participant_contexts))))
    participant_config = participant_configs[index]
    cl_client = participant.cl_context
    el_client = participant.el_context
    vc_client = participant.vc_context
    if el_client == None:
        base_name = "{0}-{1}".format(index_str, cl_client.client_name)
    else:
        base_name = "{0}-{1}-{2}".format(
            index_str, el_client.client_name, cl_client.client_name
        )
    if vc_client != None and cl_client.client_name != vc_client.client_name:
        full_name = base_name + "-{0}".format(vc_client.client_name)
    else:
        full_name = base_name
    return full_name, cl_client, el_client, participant_config


def get_public_ports_for_component(
    component, port_publisher_params, participant_index=None
):
    public_port_range = ()
    if component == "cl":
        public_port_range = __get_port_range(
            port_publisher_params.cl_public_port_start,
            MAX_PORTS_PER_CL_NODE,
            participant_index,
        )
    elif component == "el":
        public_port_range = __get_port_range(
            port_publisher_params.el_public_port_start,
            MAX_PORTS_PER_EL_NODE,
            participant_index,
        )
    elif component == "vc":
        public_port_range = __get_port_range(
            port_publisher_params.vc_public_port_start,
            MAX_PORTS_PER_VC_NODE,
            participant_index,
        )
    elif component == "remote-signer":
        public_port_range = __get_port_range(
            port_publisher_params.remote_signer_public_port_start,
            MAX_PORTS_PER_REMOTE_SIGNER_NODE,
            participant_index,
        )
    elif component == "additional_services":
        public_port_range = __get_port_range(
            port_publisher_params.additional_services_public_port_start,
            MAX_PORTS_PER_ADDITIONAL_SERVICE,
            participant_index,
        )
    elif component == "mev":
        public_port_range = __get_port_range(
            port_publisher_params.mev_public_port_start,
            MAX_PORTS_PER_MEV_NODE,
            participant_index,
        )
    elif component == "other":
        public_port_range = __get_port_range(
            port_publisher_params.other_public_port_start,
            MAX_PORTS_PER_OTHER_NODE,
            participant_index,
        )
    return [port for port in range(public_port_range[0], public_port_range[1], 1)]


def __get_port_range(port_start, max_ports_per_component, participant_index):
    if participant_index == 0:
        public_port_start = port_start
        public_port_end = public_port_start + max_ports_per_component
    else:
        public_port_start = port_start + (max_ports_per_component * participant_index)
        public_port_end = public_port_start + max_ports_per_component
    return (public_port_start, public_port_end)


def get_port_specs(port_assignments, wait=NOT_PROVIDED_WAIT):
    ports = {}
    for port_id, port in port_assignments.items():
        if port_id == constants.TCP_DISCOVERY_PORT_ID:
            ports.update(
                {
                    port_id: new_port_spec(
                        port, TCP_PROTOCOL, wait=wait, host_ip=PUBLIC_HOST_IP
                    )
                }
            )
        elif port_id in [
            constants.RPC_PORT_ID,
            constants.ENGINE_RPC_PORT_ID,
            constants.ENGINE_WS_PORT_ID,
            constants.WS_RPC_PORT_ID,
            constants.LITTLE_BIGTABLE_PORT_ID,
            constants.WS_PORT_ID,
            constants.PROFILING_PORT_ID,
        ]:
            ports.update({port_id: new_port_spec(port, TCP_PROTOCOL, wait=wait)})
        elif port_id in [
            constants.UDP_DISCOVERY_PORT_ID,
            constants.QUIC_DISCOVERY_PORT_ID,
            constants.TORRENT_PORT_ID,
        ]:
            ports.update(
                {
                    port_id: new_port_spec(
                        port, UDP_PROTOCOL, wait=wait, host_ip=PUBLIC_HOST_IP
                    )
                }
            )
        elif port_id == constants.DEBUG_PORT_ID:
            ports.update(
                {
                    port_id: new_port_spec(
                        port, TCP_PROTOCOL, WS_APPLICATION_PROTOCOL, wait=None
                    )
                }
            )
        elif port_id in [
            constants.HTTP_PORT_ID,
            constants.METRICS_PORT_ID,
            constants.VALIDATOR_HTTP_PORT_ID,
            constants.ADMIN_PORT_ID,
            constants.VALIDATOR_GRPC_PORT_ID,
            constants.RBUILDER_PORT_ID,
            constants.RBUILDER_METRICS_PORT_ID,
        ]:
            ports.update(
                {
                    port_id: new_port_spec(
                        port, TCP_PROTOCOL, HTTP_APPLICATION_PROTOCOL, wait=wait
                    )
                }
            )
        else:
            fail("Unknown port id: {}".format(port_id))
    return ports


def is_port_publisher_enabled(port_publisher):
    return (
        port_publisher.el_enabled
        or port_publisher.cl_enabled
        or port_publisher.vc_enabled
        or port_publisher.remote_signer_enabled
        or port_publisher.additional_services_enabled
        or port_publisher.mev_enabled
        or port_publisher.other_enabled
    )


def get_additional_service_standard_public_port(
    port_publisher, port_id, additional_service_index, port_index
):
    public_ports = {}
    if port_publisher.additional_services_enabled:
        public_ports_for_component = get_public_ports_for_component(
            "additional_services", port_publisher, additional_service_index
        )
        public_ports = get_port_specs({port_id: public_ports_for_component[port_index]})
    return public_ports


def get_mev_public_port(port_publisher, port_id, additional_service_index, port_index):
    public_ports = {}
    if port_publisher.mev_enabled:
        public_ports_for_component = get_public_ports_for_component(
            "mev", port_publisher, additional_service_index
        )
        public_ports = get_port_specs({port_id: public_ports_for_component[port_index]})
    return public_ports


def get_other_public_port(
    port_publisher, port_id, additional_service_index, port_index
):
    public_ports = {}
    if port_publisher.other_enabled:
        public_ports_for_component = get_public_ports_for_component(
            "other", port_publisher, additional_service_index
        )
        public_ports = get_port_specs({port_id: public_ports_for_component[port_index]})
    return public_ports


def docker_cache_image_calc(docker_cache_params, image):
    if docker_cache_params.enabled:
        if docker_cache_params.url in image:
            return image
        if constants.CONTAINER_REGISTRY.ghcr in image:
            return (
                docker_cache_params.url
                + docker_cache_params.github_prefix
                + "/".join(image.split("/")[1:])
            )
        elif constants.CONTAINER_REGISTRY.gcr in image:
            return (
                docker_cache_params.url
                + docker_cache_params.gcr_prefix
                + "/".join(image.split("/")[1:])
            )
        elif constants.CONTAINER_REGISTRY.dockerhub in image:
            return (
                docker_cache_params.url + docker_cache_params.dockerhub_prefix + image
            )

    return image


def is_alphanumeric(c):
    return ("a" <= c and c <= "z") or ("A" <= c and c <= "Z") or ("0" <= c and c <= "9")


def ensure_alphanumeric_bounds(s):
    # Trim from the start
    start = 0
    for i in range(len(s)):
        if is_alphanumeric(s[i]):
            start = i
            break

    # Trim from the end
    end = len(s)
    for i in range(len(s) - 1, -1, -1):
        if is_alphanumeric(s[i]):
            end = i + 1
            break

    return s[start:end]


def process_extra_mounts(plan, extra_mounts, extra_files_artifacts={}):
    """
    Process extra mounts by resolving extra_files references ONLY.

    Args:
        plan: The Kurtosis plan object
        extra_mounts: Dictionary where keys are mount paths and values are extra_file names
        extra_files_artifacts: Dictionary of extra files artifacts from extra_files

    Returns:
        Dictionary where keys are mount paths and values are artifact names/objects
    """
    if not extra_mounts:
        return {}

    processed_mounts = {}
    for mount_path, source in extra_mounts.items():
        # Non-string values (Files artifacts or other objects) - use directly
        if type(source) != "string":
            processed_mounts[mount_path] = source
            continue

        # Source MUST be an extra_files reference
        if source not in extra_files_artifacts:
            fail(
                "Mount source '"
                + source
                + "' not found in extra_files. All extra_mounts must reference files defined in extra_files."
            )

        processed_mounts[mount_path] = extra_files_artifacts[source]

    return processed_mounts


def get_tolerations(
    specific_container_tolerations=[], participant_tolerations=[], global_tolerations=[]
):
    toleration_list = []
    tolerations = []
    tolerations = (
        specific_container_tolerations if specific_container_tolerations else []
    )
    if not tolerations:
        tolerations = participant_tolerations if participant_tolerations else []
        if not tolerations:
            tolerations = global_tolerations if global_tolerations else []
    if tolerations != []:
        for toleration_data in tolerations:
            if toleration_data.get("toleration_seconds"):
                toleration_list.append(
                    Toleration(
                        key=toleration_data.get("key", ""),
                        value=toleration_data.get("value", ""),
                        operator=toleration_data.get("operator", ""),
                        effect=toleration_data.get("effect", ""),
                        toleration_seconds=toleration_data.get("toleration_seconds"),
                    )
                )
            else:
                toleration_list.append(
                    Toleration(
                        key=toleration_data.get("key", ""),
                        value=toleration_data.get("value", ""),
                        operator=toleration_data.get("operator", ""),
                        effect=toleration_data.get("effect", ""),
                    )
                )
    return toleration_list


def add_services_with_force_restart(
    plan, service_configs, participant_info, force_restart_attr
):
    force_restart_names = [
        name
        for name in service_configs.keys()
        if getattr(participant_info[name]["participant"], force_restart_attr, False)
        == True
    ]

    regular_configs = {
        k: v for k, v in service_configs.items() if k not in force_restart_names
    }

    services = {}
    if len(regular_configs) > 0:
        services = plan.add_services(regular_configs)

    for service_name in force_restart_names:
        services[service_name] = plan.add_service(
            service_name, service_configs[service_name], force_update=True
        )

    return services
