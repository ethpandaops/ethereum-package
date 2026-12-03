shared_utils = import_module("../shared_utils/shared_utils.star")
constants = import_module("../package_io/constants.star")

VALIDATOR_HTTP_PORT_NUM = 5056
VALIDATOR_CLIENT_METRICS_PORT_NUM = 8080
METRICS_PATH = "/metrics"

VALIDATOR_CLIENT_USED_PORTS = {
    constants.METRICS_PORT_ID: shared_utils.new_port_spec(
        VALIDATOR_CLIENT_METRICS_PORT_NUM,
        shared_utils.TCP_PROTOCOL,
        shared_utils.HTTP_APPLICATION_PROTOCOL,
    ),
}

VALIDATOR_KEYMANAGER_USED_PORTS = {
    constants.VALIDATOR_HTTP_PORT_ID: shared_utils.new_port_spec(
        VALIDATOR_HTTP_PORT_NUM,
        shared_utils.TCP_PROTOCOL,
        shared_utils.HTTP_APPLICATION_PROTOCOL,
    )
}

VERBOSITY_LEVELS = {
    constants.GLOBAL_LOG_LEVEL.error: "error",
    constants.GLOBAL_LOG_LEVEL.warn: "warn",
    constants.GLOBAL_LOG_LEVEL.info: "info",
    constants.GLOBAL_LOG_LEVEL.debug: "debug",
    constants.GLOBAL_LOG_LEVEL.trace: "trace",
}


# Returns (public_ports, public_keymanager_port_assignment) for the VC service.
# `with_keymanager` indicates whether the client exposes a keymanager port at
# all (vero does not); the assignment is only merged into the public ports by
# the client when the keymanager is actually enabled.
def get_public_ports(port_publisher, vc_index, with_keymanager=True):
    public_ports = {}
    public_keymanager_port_assignment = {}
    if port_publisher.vc_enabled:
        public_ports_for_component = shared_utils.get_public_ports_for_component(
            "vc", port_publisher, vc_index
        )
        public_port_assignments = {
            constants.METRICS_PORT_ID: public_ports_for_component[0]
        }
        if with_keymanager:
            public_keymanager_port_assignment = {
                constants.VALIDATOR_HTTP_PORT_ID: public_ports_for_component[1]
            }
        public_ports = shared_utils.get_port_specs(public_port_assignments)
    return public_ports, public_keymanager_port_assignment


# Add extra mounts - automatically handle file uploads
def apply_extra_mounts(plan, participant, extra_files_artifacts, files):
    processed_mounts = shared_utils.process_extra_mounts(
        plan, participant.vc_extra_mounts, extra_files_artifacts
    )
    for mount_path, artifact in processed_mounts.items():
        files[mount_path] = artifact


# Binary injection - mount the custom binary directory and override the
# entrypoint/cmd so the injected binary is copied into place and executed.
def apply_binary_override(
    config_args, cmd, vc_binary_artifact, binary_dest, exec_command
):
    if vc_binary_artifact == None:
        return
    config_args["files"]["/opt/bin"] = vc_binary_artifact.artifact
    config_args["entrypoint"] = ["sh", "-c"]
    config_args["cmd"] = [
        "cp /opt/bin/{0} {1} && {2} ".format(
            vc_binary_artifact.filename, binary_dest, exec_command
        )
        + " ".join(cmd)
    ]


def apply_resource_limits(config_args, participant):
    if participant.vc_min_cpu > 0:
        config_args["min_cpu"] = participant.vc_min_cpu
    if participant.vc_max_cpu > 0:
        config_args["max_cpu"] = participant.vc_max_cpu
    if participant.vc_min_mem > 0:
        config_args["min_memory"] = participant.vc_min_mem
    if participant.vc_max_mem > 0:
        config_args["max_memory"] = participant.vc_max_mem
    if len(participant.vc_devices) > 0:
        config_args["devices"] = participant.vc_devices


def get_labels(client, participant, image, cl_context, vc_index):
    return shared_utils.label_maker(
        client=client,
        client_type=constants.CLIENT_TYPES.validator,
        image=image[-constants.MAX_LABEL_LENGTH :],
        connected_client=cl_context.client_name,
        extra_labels=participant.vc_extra_labels
        | {constants.NODE_INDEX_LABEL_KEY: str(vc_index + 1)},
        supernode=participant.supernode,
    )


FF_HANDOVER_MOUNT = "/ff"
FF_NIMBUS_MOUNT = "/ff-nimbus"
FF_INTERCHANGE_FILE = FF_HANDOVER_MOUNT + "/interchange.json"
FF_VC_DATA_DIR = "/tmp/ff-vc-data"
FF_NO_WAIT_PORTS = {
    constants.METRICS_PORT_ID: shared_utils.new_port_spec(
        VALIDATOR_CLIENT_METRICS_PORT_NUM,
        shared_utils.TCP_PROTOCOL,
        shared_utils.HTTP_APPLICATION_PROTOCOL,
        wait=None,
    ),
    constants.VALIDATOR_HTTP_PORT_ID: shared_utils.new_port_spec(
        VALIDATOR_HTTP_PORT_NUM,
        shared_utils.TCP_PROTOCOL,
        shared_utils.HTTP_APPLICATION_PROTOCOL,
        wait=None,
    ),
}


# Import the fast-forward watermark, sleep until the handover start time, then exec the VC; a failed import keeps it down.
def apply_ff_handover(config_args, cmd, exec_command, import_command, ff_handover):
    if ff_handover == None:
        return
    if config_args.get("entrypoint") != None:
        fail("fast_forward cannot wrap a validator client that sets its own entrypoint")
    config_args["files"][FF_HANDOVER_MOUNT] = ff_handover.handover_artifact
    # The VC opens its ports only at the handover (or after the heal), long after Kurtosis' port wait would give up.
    config_args["ports"] = {
        port_id: FF_NO_WAIT_PORTS.get(port_id, port)
        for port_id, port in config_args["ports"].items()
    }
    wait_for_file = ff_handover.wait_for_file
    script = (
        (
            ""
            if wait_for_file == None
            else "echo ff: waiting for {0}; until [ -f {0} ]; do sleep 1; done; echo ff: {0} found at $(date -u +%H:%M:%S.%N); ".format(
                wait_for_file
            )
        )
        + "set -e; mkdir -p "
        + FF_VC_DATA_DIR
        + "; "
        + import_command
        + "; echo ff: slashing protection imported at $(date -u +%H:%M:%S.%N); . "
        + FF_HANDOVER_MOUNT
        + "/handover.env; wait=$((FF_VC_START_AT - $(date +%s))); if [ $wait -gt 0 ]; then echo ff: starting in ${wait}s, handover slot $FF_HANDOVER_SLOT; sleep $wait; fi; echo ff: starting at $(date -u +%H:%M:%S.%N); exec "
        + exec_command
        + " "
        + " ".join(cmd)
    )
    config_args["entrypoint"] = ["sh", "-c"]
    config_args["cmd"] = [script]
