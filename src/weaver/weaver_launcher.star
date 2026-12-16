shared_utils = import_module("../shared_utils/shared_utils.star")
constants = import_module("../package_io/constants.star")

OTLP_GRPC_PORT_ID = "otlp-grpc"
ADMIN_PORT_ID = "admin"

USED_PORTS = {
    OTLP_GRPC_PORT_ID: shared_utils.new_port_spec(
        constants.WEAVER_OTLP_GRPC_PORT,
        shared_utils.TCP_PROTOCOL,
    ),
    ADMIN_PORT_ID: shared_utils.new_port_spec(
        constants.WEAVER_ADMIN_PORT,
        shared_utils.TCP_PROTOCOL,
        shared_utils.HTTP_APPLICATION_PROTOCOL,
    ),
}


def launch_weaver(plan, weaver_params, global_node_selectors, global_tolerations):
    live_check = " ".join(
        [
            "/weaver/weaver registry live-check",
            "--registry '{0}'".format(weaver_params.registry),
            "--otlp-grpc-address 0.0.0.0",
            "--otlp-grpc-port {0}".format(constants.WEAVER_OTLP_GRPC_PORT),
            "--admin-port {0}".format(constants.WEAVER_ADMIN_PORT),
            "--inactivity-timeout 0",
            "--format jsonl",
        ]
    )
    plan.add_service(
        constants.WEAVER_SERVICE_NAME,
        ServiceConfig(
            image=weaver_params.image,
            ports=USED_PORTS,
            entrypoint=["/bin/sh", "-c"],
            cmd=["while true; do {0}; sleep 1; done".format(live_check)],
            node_selectors=global_node_selectors,
            tolerations=shared_utils.get_tolerations(
                global_tolerations=global_tolerations
            ),
        ),
    )
