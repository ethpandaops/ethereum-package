constants = import_module("../package_io/constants.star")
static_files = import_module("../static_files/static_files.star")
vc_shared = import_module("../vc/vc_shared.star")
disruptoor = import_module("../disruptoor/disruptoor_launcher.star")

RETH_SERVICE_NAME = "ff-reth"
RETH_B_SERVICE_NAME = "ff-reth-b"
DRIP_SERVICE_NAME = "ff-drip"
ENGINE_PORT = 8551
RPC_PORT = 8545
HANDOVER_ARTIFACT = "ff-handover"
INSERT_REPORT_ARTIFACT = "ff-insert-report"
WATERMARK_ARTIFACT = "ff-watermark"
NIMBUS_HANDOVER_ARTIFACT = "ff-handover-nimbus"
DEFAULT_NIMBUS_IMAGE = "ethpandaops/nimbus-eth2:unstable"

# One `timeskip serve` worker per builder EL; its API on WORKER_API_PORT, its checkpoint beacon
# API at the root of WORKER_BEACON_PORT.
WORKER_SERVICE_NAME = "ff-worker"
WORKER_B_SERVICE_NAME = "ff-worker-b"
WORKER_API_PORT = 5000
WORKER_BEACON_PORT = 5052
WORKER_CONFIG_DIR = "/config"
WORKER_DATA_DIR = "/data"
WORKER_EXPORT_DIR = "/data/export"

HANDOVER_DIR = "/ff/handover"
REPORT_DIR = "/ff/report"
WATERMARK_DIR = "/ff/watermark"
HANDOVER_FILE = WATERMARK_DIR + "/handover.json"
SCRIPTS_DIR = "/ff-scripts"
DISRUPTOOR_SERVICE_NAME = disruptoor.SERVICE_NAME
DISRUPTOOR_PORT = disruptoor.HTTP_PORT_NUMBER
# The disruptoor partition that keeps the second run's beacon nodes off the first run's until the playbook clears it.
RUNS_PARTITION_NAME = "ff-runs"

# Slots generated past the wall clock, for the blocks published at their own slot times until handover.
GENERATE_AHEAD_SLOTS = 32
# Handover slot distance from the wall clock once every node holds the dripped head: watermark, VC start, warm-up.
HANDOVER_LEAD_SLOTS = 4
# Validator clients start this long before the handover slot, after the previous slot's attestations are due.
VC_LEAD_SECONDS = 6


def new_handover(plan, fast_forward, participants):
    has_nimbus_vc = False
    for participant in participants:
        if (
            participant.use_separate_vc
            and participant.vc_type == constants.VC_TYPE.nimbus
        ):
            has_nimbus_vc = True
    tools_artifact = None
    if fast_forward.runs != None:
        tools_artifact = plan.run_sh(
            name="ff-tools",
            description="Copying a static busybox for the second run's validator client gate",
            image=fast_forward.busybox_image,
            run="mkdir -p /ff-tools && cp /bin/busybox /ff-tools/",
            store=[StoreSpec(src="/ff-tools", name="ff-tools")],
        ).files_artifacts[0]
    return struct(
        handover_artifact=WATERMARK_ARTIFACT,
        nimbus_artifact=NIMBUS_HANDOVER_ARTIFACT if has_nimbus_vc else None,
        gate=None,
        split_epoch=None
        if fast_forward.runs == None
        else fast_forward.runs.split_epoch,
        tools_artifact=tools_artifact,
    )


# A second-run participant's validator client stays off until its own beacon node follows the finalizing run, which
# happens only after the partition is cleared (the assertoor playbook's heal): its keys then sign on that run.
def handover_for(ff_handover, participant, beacon_url):
    if ff_handover == None or participant.ff_role != "fork":
        return ff_handover
    return struct(
        handover_artifact=ff_handover.handover_artifact,
        nimbus_artifact=ff_handover.nimbus_artifact,
        gate=struct(
            beacon_url=beacon_url,
            min_finalized_epoch=ff_handover.split_epoch,
            tools_artifact=ff_handover.tools_artifact,
        ),
    )


# Inclusive validator index ranges of the "a" and "b" participants; keys are assigned in participant order.
def role_ranges(participants):
    ranges = {"main": [], "fork": []}
    start = 0
    for participant in participants:
        if participant.validator_count > 0:
            ranges[participant.ff_role].append(
                "{0}-{1}".format(start, start + participant.validator_count - 1)
            )
        start += participant.validator_count
    return ",".join(ranges["main"]), ",".join(ranges["fork"])


def on_role(items, participants, role):
    return [
        item
        for item, participant in zip(items, participants)
        if participant.ff_role == role
    ]


def check_participants(participants):
    for participant in participants:
        if (
            participant.use_separate_vc != True
            and participant.cl_type != constants.CL_TYPE.grandine
        ):
            fail(
                "fast_forward needs a separate validator client for every participant except Grandine"
            )


def describe(plan, fast_forward):
    if fast_forward.state == "activating":
        plan.print(
            "fast_forward: generating up to slot {0}; validators take over {1} slots before {2} activates live at epoch {3}; beacon nodes get the history {4}".format(
                fast_forward.handover_slot,
                fast_forward.slots_before,
                fast_forward.until_name,
                fast_forward.target_epoch,
                "from its last finalized checkpoint (history: checkpoint)"
                if fast_forward.history == "checkpoint"
                else "block by block from genesis (history: full)",
            )
        )
        return
    plan.print(
        "fast_forward: generating until {0} at epoch {1}; history runs to the start of epoch {2}{3}; beacon nodes get it {4}".format(
            fast_forward.state,
            fast_forward.target_epoch,
            fast_forward.end_epoch,
            ""
            if fast_forward.cutoff_fork == None
            else ", {0} activates live at epoch {1}".format(
                fast_forward.cutoff_fork, fast_forward.cutoff_epoch
            ),
            "from its last finalized checkpoint (history: checkpoint)"
            if fast_forward.history == "checkpoint"
            else "block by block from genesis (history: full)",
        )
    )


def add_reth(plan, fast_forward, el_cl_data, jwt_file, name=RETH_SERVICE_NAME):
    return plan.add_service(
        name=name,
        config=ServiceConfig(
            image=fast_forward.el_image,
            cmd=[
                "node",
                "--chain="
                + constants.GENESIS_CONFIG_MOUNT_PATH_ON_CONTAINER
                + "/genesis.json",
                "--datadir=/data",
                "--authrpc.addr=0.0.0.0",
                "--authrpc.port={0}".format(ENGINE_PORT),
                "--authrpc.jwtsecret=" + constants.JWT_MOUNT_PATH_ON_CONTAINER,
                "--disable-discovery",
                "--max-outbound-peers=0",
                "--max-inbound-peers=0",
                # MDBX's default 4 GB growth step is fully allocated in the container layer.
                "--db.growth-step=64MB",
                "--db.max-size=64GB",
                # The worker's transaction load goes in through JSON-RPC.
                "--http",
                "--http.addr=0.0.0.0",
                "--http.port={0}".format(RPC_PORT),
                "--http.api=eth,net,web3,txpool",
            ],
            files={
                constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: el_cl_data.files_artifact_uuid,
                constants.JWT_MOUNTPOINT_ON_CLIENTS: jwt_file,
            },
            ports={
                "engine-rpc": PortSpec(
                    number=ENGINE_PORT,
                    transport_protocol="TCP",
                    application_protocol="http",
                    wait="60s",
                ),
                # The worker's transaction load sends through it.
                "rpc": PortSpec(
                    number=RPC_PORT,
                    transport_protocol="TCP",
                    application_protocol="http",
                    wait="60s",
                ),
            },
        ),
    )


# Generation takes about 10 ms per slot natively; leave room for a slower, shared Docker VM.
# Unloaded runs generate about 60 slots/s; with a transaction load each slot carries ~100M gas and a run manages about
# 6-10 slots/s (10-day: 76k slots in 2.7 h), so allow 2 slots/s.
def generation_wait(fast_forward):
    per_second = 2 if fast_forward.tx_load != None else 10
    return 600 + fast_forward.target_slot // per_second


def node_specs(all_el_contexts, all_cl_contexts):
    return " ".join(
        [
            "{0}={1}@{2}".format(
                cl.beacon_service_name, cl.beacon_http_url, el.rpc_http_url
            )
            for cl, el in zip(all_cl_contexts, all_el_contexts)
        ]
    )


# Prysm sends its post-envelope forkchoice update from a goroutine, so updates reorder unless each payload lands first.
def el_confirm_nodes(all_cl_contexts):
    return ",".join(
        [
            ctx.beacon_service_name
            for ctx in all_cl_contexts
            if ctx.client_name == constants.CL_TYPE.prysm
        ]
    )


# Publishing a long history takes many slots of wall clock (a 72k-slot history took about 45 minutes, 225 slots,
# to generate and insert on three A nodes), and the drip publishes what the wall clock passed meanwhile before the
# handover. Both the generated lead and the allowed insert gap grow with the history, four times faster when every
# block carries transaction load to execute.
def max_insert_gap(fast_forward):
    per = 32 if fast_forward.tx_load != None else 128
    return max(GENERATE_AHEAD_SLOTS, fast_forward.target_slot // per + 32)


# Publishes the generated history into the beacon nodes (history: full generates it here first), then drips the
# later blocks at their slot times and picks the handover slot once every slow step is done.
def launch(
    plan,
    fast_forward,
    handover,
    network_params,
    el_cl_data,
    jwt_file,
    all_el_contexts,
    all_cl_contexts,
    participants,
    validator_count,
    disruptoor_launch,
):
    if fast_forward.runs != None:
        isolate_runs(plan, fast_forward, disruptoor_launch)
    publish(
        plan,
        fast_forward,
        network_params,
        el_cl_data,
        jwt_file,
        all_el_contexts,
        all_cl_contexts,
        participants,
        validator_count,
    )

    # Teku starts gossip only on a sync-state change or a new peer while near the head; API import triggers neither.
    for ctx, participant in zip(all_cl_contexts, participants):
        if ctx.client_name != constants.CL_TYPE.teku:
            continue
        # A restarted container gets a new network namespace without the partition's rules, so a second-run Teku is
        # left alone (the heal's new peers start its gossip) and the partition goes back right after a first-run one.
        if fast_forward.runs != None and participant.ff_role == "fork":
            continue
        plan.stop_service(name=ctx.beacon_service_name)
        plan.start_service(name=ctx.beacon_service_name)
        if fast_forward.runs != None:
            apply_runs_partition(
                plan, fast_forward, "ff-partition-{0}".format(ctx.beacon_service_name)
            )

    # With runs, the drip and the handover cover the first run's nodes only; the second run's wait for the heal.
    a_el_contexts = on_role(all_el_contexts, participants, "main")
    a_cl_contexts = on_role(all_cl_contexts, participants, "main")
    drip(
        plan,
        fast_forward,
        node_specs(a_el_contexts, a_cl_contexts),
        el_confirm_nodes(a_cl_contexts),
    )
    choose_handover_slot(plan, fast_forward)

    if handover.nimbus_artifact != None:
        nimbus_image = DEFAULT_NIMBUS_IMAGE
        for participant in participants:
            if participant.cl_type == constants.CL_TYPE.nimbus:
                nimbus_image = participant.cl_image
        plan.run_sh(
            name="ff-nimbus-slashingdb",
            description="Building the Nimbus slashing-protection database from the fast-forward watermark",
            image=nimbus_image,
            files={"/ff": WATERMARK_ARTIFACT},
            run="mkdir -p /tmp/ff-nimbus && nimbus_beacon_node slashingdb import --validators-dir=/tmp/ff-nimbus /ff/interchange.json",
            store=[StoreSpec(src="/tmp/ff-nimbus", name=NIMBUS_HANDOVER_ARTIFACT)],
            wait="2m",
        )


# Once every slow step is done, the drip picks the handover slot and writes the watermark for it.
def choose_handover_slot(plan, fast_forward):
    result = plan.wait(
        service_name=DRIP_SERVICE_NAME,
        # Kurtosis hands exec output to extractors as a string, so read the status with the shell.
        recipe=ExecRecipe(
            command=[
                "sh",
                "-c",
                'printf %s "$(grep -o \'"status":"[a-z]*"\' {0} | cut -d\'"\' -f4)"'.format(
                    HANDOVER_FILE
                ),
            ],
        ),
        field="output",
        assertion="IN",
        target_value=["selected", "delivered", "failed"],
        timeout="6m",
    )
    plan.verify(
        value=result["output"],
        assertion="!=",
        target_value="failed",
        description="fast_forward handover: see {0} in the ff-drip service".format(
            HANDOVER_FILE
        ),
    )
    # The validator clients' wrapper sources an env file; derive it from replay-beacon's JSON.
    plan.exec(
        service_name=DRIP_SERVICE_NAME,
        recipe=ExecRecipe(
            command=[
                "sh",
                "-c",
                'f={0}; v() {{ sed -n "s/.*\\"$1\\": *\\([0-9]*\\).*/\\1/p" $f; }}; '.format(
                    HANDOVER_FILE
                )
                + 'printf "FF_HANDOVER_SLOT=%s\\nFF_VC_START_AT=%s\\n" "$(v handover_slot)" "$(v vc_start_at)" > {0}/handover.env && cat {0}/handover.env'.format(
                    WATERMARK_DIR
                ),
            ]
        ),
        description="Writing the validator clients' handover env file",
    )
    # The watermark at the handover slot; with a partition, merged with B's, whose keys sign again after the heal.
    sources = [
        '"{0}/v1/interchange?through_slot=$FF_HANDOVER_SLOT"'.format(
            worker_url(WORKER_SERVICE_NAME)
        )
    ]
    if fast_forward.runs != None:
        sources.append(
            '"{0}/v1/interchange?through_slot=tip"'.format(
                worker_url(WORKER_B_SERVICE_NAME)
            )
        )
    plan.exec(
        service_name=DRIP_SERVICE_NAME,
        recipe=ExecRecipe(
            command=[
                "sh",
                "-c",
                ". {0}/handover.env && timeskip interchange merge --out {0}/interchange.json {1}".format(
                    WATERMARK_DIR, " ".join(sources)
                ),
            ]
        ),
        description="Fetching the fast-forward watermark for the handover slot",
    )
    plan.store_service_files(
        service_name=DRIP_SERVICE_NAME,
        src=WATERMARK_DIR,
        name=WATERMARK_ARTIFACT,
    )


# The drip keeps publishing until the handover slot; a block it could not deliver means a node starts its validators
# on a gap, so bootstrap fails instead of looking done.
def confirm_delivered(plan):
    result = plan.wait(
        service_name=DRIP_SERVICE_NAME,
        recipe=ExecRecipe(
            command=[
                "sh",
                "-c",
                'printf %s "$(grep -o \'"status":"[a-z]*"\' {0} | cut -d\'"\' -f4)"'.format(
                    HANDOVER_FILE
                ),
            ],
        ),
        field="output",
        assertion="IN",
        target_value=["delivered", "failed"],
        timeout="10m",
        description="Waiting for the drip to deliver every block through the handover slot",
    )
    plan.verify(
        value=result["output"],
        assertion="==",
        target_value="delivered",
        description="fast_forward drip delivered through the handover slot (otherwise see {0} in the ff-drip service)".format(
            HANDOVER_FILE
        ),
    )


# Loads the keys of in-process validators (Grandine) through their keymanager at the validator start time.
def load_in_process_keys(
    plan, fast_forward, all_cl_contexts, participants, validator_data
):
    specs = []
    files = {}
    for index, participant in enumerate(participants):
        if participant.use_separate_vc or participant.validator_count == 0:
            continue
        ctx = all_cl_contexts[index]
        keystores = validator_data.per_node_keystores[index]
        mount = "/keys-{0}".format(index)
        files[mount] = keystores.files_artifact_uuid
        specs.append(
            "{0}=http://{1}:{2}@{3}/{4}:{3}/{5}".format(
                ctx.beacon_service_name,
                ctx.beacon_service_name,
                vc_shared.VALIDATOR_HTTP_PORT_NUM,
                mount,
                keystores.teku_keys_relative_dirpath,
                keystores.teku_secrets_relative_dirpath,
            )
        )
    if len(specs) == 0:
        return
    files[WATERMARK_DIR] = WATERMARK_ARTIFACT
    files[SCRIPTS_DIR] = plan.upload_files(
        src=static_files.FAST_FORWARD_SCRIPTS_DIRPATH, name="ff-scripts"
    )
    files[constants.KEYMANAGER_MOUNT_PATH_ON_CLIENTS] = plan.upload_files(
        src=static_files.KEYMANAGER_PATH_FILEPATH, name="ff-keymanager-token"
    )
    plan.run_sh(
        name="ff-keymanager-import",
        description="Loading in-process validator keys and their watermark through the keymanager",
        image=fast_forward.image,
        files=files,
        run="python3 -u {0}/keymanager_import.py --handover {1} --token-file {2} {3}".format(
            SCRIPTS_DIR,
            WATERMARK_DIR,
            constants.KEYMANAGER_MOUNT_PATH_ON_CONTAINER,
            " ".join(specs),
        ),
        wait="5m",
    )


# Fails unless every beacon node shows the target state requested by fast_forward.until.
def wait_for_target(plan, fast_forward, all_cl_contexts, port_id):
    endpoint, extract, target = {
        "activating": (
            "/eth/v1/beacon/headers/head",
            ".data.header.message.slot | tonumber",
            fast_forward.target_slot,
        ),
        "activated": (
            "/eth/v1/beacon/headers/head",
            ".data.header.message.slot | tonumber",
            fast_forward.target_slot,
        ),
        "justified": (
            "/eth/v1/beacon/states/head/finality_checkpoints",
            ".data.current_justified.epoch | tonumber",
            fast_forward.target_epoch,
        ),
        "finalized": (
            "/eth/v1/beacon/states/head/finality_checkpoints",
            ".data.finalized.epoch | tonumber",
            fast_forward.target_epoch,
        ),
    }[fast_forward.state]
    plan.print(
        "Waiting for every beacon node to reach {0} {1}".format(
            fast_forward.state, target
        )
    )
    for cl_context in all_cl_contexts:
        plan.wait(
            recipe=GetHttpRequestRecipe(
                endpoint=endpoint,
                port_id=port_id,
                extract={"value": extract},
            ),
            field="extract.value",
            assertion=">=",
            target_value=target,
            timeout="40m",
            service_name=cl_context.beacon_service_name,
        )
    plan.print("Every beacon node reached {0} {1}".format(fast_forward.state, target))


def worker_url(name):
    return "http://{0}:{1}".format(name, WORKER_API_PORT)


def slots_per_epoch(network_params):
    return 8 if network_params.preset == "minimal" else 32


# Attester records a worker keeps: the generated lead plus two epochs, at least the generator's default.
def attester_history(fast_forward):
    return max(256, generated_lead(fast_forward) + 64)


# What the finished run must show before its worker reports ready: the target state requested by fast_forward.until.
def worker_expect(fast_forward):
    if fast_forward.state in ("activating", "activated"):
        return ["head_slot: {0}".format(fast_forward.target_slot)]
    return [
        "{0}_epoch: {1}".format(fast_forward.state, fast_forward.target_epoch),
    ]


# Slots generated past the wall clock: the insert gap the publish may take, plus the handover lead the drip adds
# after it, plus GENERATE_AHEAD_SLOTS of headroom (an activating handover reaches further ahead). replay-beacon still
# refuses a handover past the last generated slot, as when max_slot cuts generation short.
def generated_lead(fast_forward):
    ahead = max_insert_gap(fast_forward) + HANDOVER_LEAD_SLOTS + GENERATE_AHEAD_SLOTS
    if fast_forward.handover_slot != None:
        ahead += fast_forward.handover_slot - fast_forward.genesis_slot
    return ahead


# Generates generated_lead slots past the wall clock, never past max_slot.
def worker_wall_clock_stop(fast_forward):
    stop = ["ahead_slots: {0}".format(generated_lead(fast_forward))]
    if fast_forward.max_slot != None:
        stop.append("max_slot: {0}".format(fast_forward.max_slot))
    return stop


# One `timeskip serve` worker generating from its own builder EL; it starts generating as it starts.
def add_worker(
    plan,
    fast_forward,
    network_params,
    el_cl_data,
    jwt_file,
    reth,
    validator_count,
    name,
    stop,
    expect,
    split=None,
):
    tx_load = fast_forward.tx_load
    lines = [
        "testnet_dir: " + constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS,
        "validator_count: {0}".format(validator_count),
        # A service name: a runtime IP would not render inside the template.
        "engine_url: http://{0}:{1}".format(reth.name, ENGINE_PORT),
        "jwt_secret: " + constants.JWT_MOUNT_PATH_ON_CONTAINER,
        "data_dir: " + WORKER_DATA_DIR,
        "api_port: {0}".format(WORKER_API_PORT),
        "beacon_port: {0}".format(WORKER_BEACON_PORT),
        # feed-engine prunes up to the anchor; after a full-history burst the package drops the payloads.
        "prune: true",
        # A handover cutoff needs an epoch of attester records before it, and lands up to the lead behind the tip.
        "attester_history: {0}".format(attester_history(fast_forward)),
        "stop:",
    ]
    lines += ["  " + line for line in stop]
    if expect:
        lines.append("expect:")
        lines += ["  " + line for line in expect]
    if split != None:
        lines.append("split:")
        lines += ["  " + line for line in split]
    if tx_load != None:
        # Load starts at the split, so the runs' shared prefix stays the same.
        lines += [
            "load:",
            "  rpc_url: http://{0}:{1}".format(reth.name, RPC_PORT),
            "  gas_per_block: {0}".format(tx_load.gas_per_block),
            "  tx_gas: {0}".format(tx_load.tx_gas),
            "  senders: {0}".format(tx_load.senders),
        ]
        if fast_forward.runs != None:
            lines.append("  from_slot: {0}".format(fast_forward.runs.split_slot))
    config = plan.render_templates(
        config={
            "worker.yaml": struct(template="\n".join(lines) + "\n", data={}),
        },
        name=name + "-config",
    )
    return plan.add_service(
        name=name,
        config=ServiceConfig(
            image=fast_forward.image,
            cmd=["serve", "--config", WORKER_CONFIG_DIR + "/worker.yaml"],
            env_vars={
                "TIMESKIP_MNEMONIC": network_params.preregistered_validator_keys_mnemonic
            },
            files={
                constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: el_cl_data.files_artifact_uuid,
                constants.JWT_MOUNTPOINT_ON_CLIENTS: jwt_file,
                WORKER_CONFIG_DIR: config,
            },
            ports={
                "api": PortSpec(
                    number=WORKER_API_PORT,
                    transport_protocol="TCP",
                    application_protocol="http",
                    wait="60s",
                ),
                "beacon": PortSpec(
                    number=WORKER_BEACON_PORT,
                    transport_protocol="TCP",
                    application_protocol="http",
                    wait=None,
                ),
            },
        ),
    )


# Fails as soon as the worker reports failed; its terminal state is written only after the run is validated.
def wait_for_worker(plan, fast_forward, name):
    result = plan.wait(
        service_name=name,
        recipe=GetHttpRequestRecipe(
            port_id="api",
            endpoint="/v1/status",
            extract={"state": ".state"},
        ),
        field="extract.state",
        assertion="IN",
        target_value=["ready", "failed"],
        timeout="{0}s".format(generation_wait(fast_forward)),
        interval="5s",
        description="Waiting for {0} to generate and validate its run".format(name),
    )
    plan.verify(
        value=result["extract.state"],
        assertion="==",
        target_value="ready",
        description="{0} reports ready (otherwise see GET /v1/status and its log)".format(
            name
        ),
    )


def replay_command(worker, nodes, el_confirm, args):
    return "timeskip replay-beacon --worker {0} {1} --el-confirm={2} {3}".format(
        worker, args, el_confirm, nodes
    )


# history: checkpoint, before any beacon node starts: the worker generates the chain while
# feed-engine streams its payloads into every EL up to the anchor; the beacon nodes then checkpoint-sync from the
# worker's beacon port.
def generate_checkpoint(
    plan,
    fast_forward,
    network_params,
    el_cl_data,
    jwt_file,
    all_el_contexts,
    participants,
    validator_count,
):
    check_participants(participants)
    describe(plan, fast_forward)
    reth = add_reth(plan, fast_forward, el_cl_data, jwt_file)
    add_worker(
        plan,
        fast_forward,
        network_params,
        el_cl_data,
        jwt_file,
        reth,
        validator_count,
        WORKER_SERVICE_NAME,
        worker_wall_clock_stop(fast_forward),
        worker_expect(fast_forward),
    )
    engines = " ".join(
        [
            "{0}=http://{1}:{2}".format(
                el.service_name, el.ip_addr, el.engine_rpc_port_num
            )
            for el in all_el_contexts
        ]
    )
    plan.run_sh(
        name="ff-feed",
        description="Feeding every EL up to the fast-forward run's anchor while the worker generates it",
        image=fast_forward.image,
        files={constants.JWT_MOUNTPOINT_ON_CLIENTS: jwt_file},
        run=" && ".join(
            [
                "mkdir -p " + HANDOVER_DIR,
                "echo feed_start=$(date +%s.%N) > " + HANDOVER_DIR + "/timing.txt",
                "timeskip feed-engine --worker {0} --jwt-secret {1} --prune --report {2}/feed.json {3}".format(
                    worker_url(WORKER_SERVICE_NAME),
                    constants.JWT_MOUNT_PATH_ON_CONTAINER,
                    HANDOVER_DIR,
                    engines,
                ),
                "echo feed_end=$(date +%s.%N) >> " + HANDOVER_DIR + "/timing.txt",
            ]
        ),
        store=[StoreSpec(src=HANDOVER_DIR, name=HANDOVER_ARTIFACT)],
        wait="{0}s".format(generation_wait(fast_forward)),
    )
    wait_for_worker(plan, fast_forward, WORKER_SERVICE_NAME)
    plan.remove_service(name=RETH_SERVICE_NAME)


# Publishes the generated history into the beacon nodes up to the wall slot (history: full
# generates it here first, B before A with a partition) with replay-beacon bursts.
def publish(
    plan,
    fast_forward,
    network_params,
    el_cl_data,
    jwt_file,
    all_el_contexts,
    all_cl_contexts,
    participants,
    validator_count,
):
    insert_timeout = max(300, fast_forward.target_slot)
    if fast_forward.history == "checkpoint":
        plan.run_sh(
            name="ff-insert-tail",
            description="Publishing the blocks after the checkpoint anchor into every beacon node",
            image=fast_forward.image,
            run=" && ".join(
                [
                    "mkdir -p " + REPORT_DIR,
                    replay_command(
                        worker_url(WORKER_SERVICE_NAME),
                        node_specs(all_el_contexts, all_cl_contexts),
                        el_confirm_nodes(all_cl_contexts),
                        "--from anchor --until wall --timeout 600 --max-gap-slots {0} --report {1}/insert.json".format(
                            max_insert_gap(fast_forward), REPORT_DIR
                        ),
                    ),
                ]
            ),
            store=[StoreSpec(src=REPORT_DIR, name=INSERT_REPORT_ARTIFACT)],
            wait="15m",
        )
        prune_payloads(plan, fast_forward, [WORKER_SERVICE_NAME])
        return

    check_participants(participants)
    describe(plan, fast_forward)
    runs = fast_forward.runs
    a_split = None
    if runs != None:
        a_ranges, b_ranges = role_ranges(participants)
        if a_ranges == "" or b_ranges == "":
            fail("fast_forward.runs needs validators on both runs (ff_run)")
        plan.print(
            "fast_forward.runs: split at slot {0}; {1} validators {2}, {3} validators {4}; {3} runs to slot {5}".format(
                runs.split_slot,
                runs.main,
                a_ranges,
                runs.fork,
                b_ranges,
                runs.fork_last_slot,
            )
        )
        a_split = [
            "slot: {0}".format(runs.split_slot),
            'proposers: "{0}"'.format(a_ranges),
        ]
        # B first: its unfinalized fork choice makes it the slow one, and A's wall-clock lead starts after it.
        reth_b = add_reth(plan, fast_forward, el_cl_data, jwt_file, RETH_B_SERVICE_NAME)
        add_worker(
            plan,
            fast_forward,
            network_params,
            el_cl_data,
            jwt_file,
            reth_b,
            validator_count,
            WORKER_B_SERVICE_NAME,
            ["until_slot: {0}".format(runs.fork_last_slot)],
            [],
            split=[
                "slot: {0}".format(runs.split_slot),
                'proposers: "{0}"'.format(b_ranges),
                "expect_prefix_finality: true",
            ],
        )
        wait_for_worker(plan, fast_forward, WORKER_B_SERVICE_NAME)
        plan.remove_service(name=RETH_B_SERVICE_NAME)
        # B's nodes take B before A starts generating, so A's lead on the wall clock is not spent waiting.
        # B ends before the wall clock and its nodes have no validators yet: no gap check.
        b_els = on_role(all_el_contexts, participants, "fork")
        b_cls = on_role(all_cl_contexts, participants, "fork")
        plan.run_sh(
            name="ff-insert-b",
            description="Publishing the second run into its own beacon nodes",
            image=fast_forward.image,
            run="mkdir -p {0} && {1}".format(
                REPORT_DIR,
                replay_command(
                    worker_url(WORKER_B_SERVICE_NAME),
                    node_specs(b_els, b_cls),
                    el_confirm_nodes(b_cls),
                    "--until tip --no-gap-check --timeout {0} --report {1}/insert-b.json".format(
                        insert_timeout, REPORT_DIR
                    ),
                ),
            ),
            store=[StoreSpec(src=REPORT_DIR, name="ff-insert-b-report")],
            wait="{0}s".format(insert_timeout + 60),
        )

    reth = add_reth(plan, fast_forward, el_cl_data, jwt_file)
    add_worker(
        plan,
        fast_forward,
        network_params,
        el_cl_data,
        jwt_file,
        reth,
        validator_count,
        WORKER_SERVICE_NAME,
        worker_wall_clock_stop(fast_forward),
        worker_expect(fast_forward),
        split=a_split,
    )
    wait_for_worker(plan, fast_forward, WORKER_SERVICE_NAME)
    plan.remove_service(name=RETH_SERVICE_NAME)

    a_els = on_role(all_el_contexts, participants, "main")
    a_cls = on_role(all_cl_contexts, participants, "main")
    plan.run_sh(
        name="ff-insert",
        description="Publishing the generated chain up to the wall slot into every beacon node",
        image=fast_forward.image,
        run="mkdir -p {0} && {1}".format(
            HANDOVER_DIR,
            replay_command(
                worker_url(WORKER_SERVICE_NAME),
                node_specs(a_els, a_cls),
                el_confirm_nodes(a_cls),
                "--until wall --timeout {0} --max-gap-slots {1} --report {2}/insert.json".format(
                    insert_timeout, max_insert_gap(fast_forward), HANDOVER_DIR
                ),
            ),
        ),
        store=[StoreSpec(src=HANDOVER_DIR, name=HANDOVER_ARTIFACT)],
        wait="{0}s".format(insert_timeout + 60),
    )
    prune_payloads(
        plan,
        fast_forward,
        [WORKER_SERVICE_NAME] + ([WORKER_B_SERVICE_NAME] if runs != None else []),
    )


# Beacon nodes now hold the history and feed their own ELs, so no generated payload is read again.
def prune_payloads(plan, fast_forward, workers):
    plan.run_sh(
        name="ff-prune-payloads",
        description="Dropping the generated payloads from the timeskip workers",
        image=fast_forward.curl_image,
        run=" && ".join(
            [
                'last=$(curl -fsS {0}/v1/status | sed -n \'s/.*"last_slot":\\([0-9]*\\).*/\\1/p\') && curl -fsS -X POST "{0}/v1/prune?before_slot=$((last + 1))&payloads_only=true"'.format(
                    worker_url(worker)
                )
                for worker in workers
            ]
        ),
        wait="5m",
    )


# replay-beacon publishes the blocks after every node's head at their slot times, in the background, and picks the
# handover slot as soon as every node holds the current block; it then publishes up to that slot.
def drip(plan, fast_forward, nodes, el_confirm):
    args = "--slot-time --handover-lead-slots {0} --vc-lead-seconds {1} --out {2} --report {3}/drip.json".format(
        HANDOVER_LEAD_SLOTS, VC_LEAD_SECONDS, HANDOVER_FILE, WATERMARK_DIR
    )
    if fast_forward.handover_slot != None:
        args += " --handover-slot {0}".format(fast_forward.handover_slot)
    # The service outlives the publishing, so its files can be read afterwards.
    plan.add_service(
        name=DRIP_SERVICE_NAME,
        config=ServiceConfig(
            image=fast_forward.image,
            entrypoint=["sh", "-c"],
            cmd=[
                "mkdir -p {0}; ".format(WATERMARK_DIR)
                + replay_command(
                    worker_url(WORKER_SERVICE_NAME), nodes, el_confirm, args
                )
                + "; echo $? > {0}/exit; sleep infinity".format(WATERMARK_DIR)
            ],
        ),
    )


def disruptoor_url(fast_forward):
    if fast_forward.disruptoor_url != None:
        return fast_forward.disruptoor_url.rstrip("/")
    return "http://{0}:{1}".format(DISRUPTOOR_SERVICE_NAME, DISRUPTOOR_PORT)


# Keeps the second run's beacon nodes off the first run's with a disruptoor cl_p2p partition between the runs' beacon
# nodes, applied once they exist and before any history is published. The second run's ELs stay peerless through
# their own flags (no discovery, no boot nodes) until the deep-reorg playbook peers them after their local reorg.
# Launches disruptoor as the disruptoor additional service would, with disruptoor_params' own rules plus the runs
# partition, unless fast_forward.disruptoor_url names one, e.g. on rootless Docker, where Kurtosis can't hand a service
# the user's Docker socket. Either way the partition is then upserted, which also waits for disruptoor to answer.
def isolate_runs(plan, fast_forward, disruptoor_launch):
    if fast_forward.disruptoor_url == None:
        disruptoor.launch_disruptoor(
            plan,
            disruptoor_launch.params,
            disruptoor_launch.global_node_selectors,
            disruptoor_launch.global_tolerations,
            disruptoor_launch.port_publisher,
            disruptoor_launch.index,
            disruptoor_launch.docker_cache_params,
            extra_partitions=[runs_partition(fast_forward)],
        )
    apply_runs_partition(plan, fast_forward, "ff-partition")


def runs_partition(fast_forward):
    runs = fast_forward.runs
    return {
        "name": RUNS_PARTITION_NAME,
        "groups": [
            {"ff-run": runs.main, "client-type": "beacon"},
            {"ff-run": runs.fork, "client-type": "beacon"},
        ],
        "scope": ["cl_p2p"],
    }


# Upserts the runs partition into disruptoor's state and leaves every other rule: read the state with its ETag,
# replace or add the partition, and write it back only if nobody changed it meanwhile (412), retrying.
def apply_runs_partition(plan, fast_forward, name):
    runs = fast_forward.runs
    plan.run_sh(
        name=name,
        description="Partitioning the {0} and {1} beacon nodes with disruptoor".format(
            runs.main, runs.fork
        ),
        image=fast_forward.curl_image,
        run="\n".join(
            [
                "set -e",
                "u={0}".format(disruptoor_url(fast_forward)),
                "p='{0}'".format(json.encode(runs_partition(fast_forward))),
                "n=0; until curl -fsS -o /dev/null $u/v1/healthz; do n=$((n+1)); [ $n -lt 60 ]; sleep 1; done",
                # Kurtosis wraps the script, so it ends on a status rather than calling exit.
                "ok=0",
                "for i in 1 2 3 4 5 6 7 8 9 10; do",
                "  curl -fsS -D /tmp/h -o /tmp/s $u/v1/state",
                "  etag=$(sed -n 's/^[Ee][Tt][Aa][Gg]: *//p' /tmp/h | tr -d '\\r')",
                "  jq --argjson p \"$p\" '.partitions = ([(.partitions // [])[] | select(.name != $p.name)] + [$p])' /tmp/s > /tmp/n",
                "  code=$(curl -sS -o /tmp/r -w '%{http_code}' -X PUT -H 'Content-Type: application/json' -H \"If-Match: $etag\" --data @/tmp/n $u/v1/state)",
                '  case "$code" in 2??) echo "partition {0} applied"; ok=1; break;; 412) sleep 1;; *) cat /tmp/r; break;; esac'.format(
                    RUNS_PARTITION_NAME
                ),
                "done",
                '[ "$ok" = 1 ]',
            ]
        ),
        wait="3m",
    )


# The assertoor test entry for playbooks/dev/fast-forward-deep-reorg.yaml: where the workers and disruptoor are, and
# which beacon nodes and ELs follow which run.
def deep_reorg_test(fast_forward, all_participants, participants):
    runs = fast_forward.runs
    nodes = {"main": [], "fork": []}
    first = 0
    for ctx, participant in zip(all_participants, participants):
        nodes[participant.ff_role].append(
            {
                "name": ctx.cl_context.beacon_service_name,
                "beacon": ctx.cl_context.beacon_http_url,
                "rpc": ctx.el_context.rpc_http_url,
                "validators": ""
                if participant.validator_count == 0
                else "{0}-{1}".format(first, first + participant.validator_count - 1),
            }
        )
        first += participant.validator_count
    a_ranges, b_ranges = role_ranges(participants)
    return {
        "file": fast_forward.playbook,
        "config": {
            "disruptoorApiUrl": disruptoor_url(fast_forward),
            "partitionName": RUNS_PARTITION_NAME,
            "workerAUrl": worker_url(WORKER_SERVICE_NAME),
            "workerBUrl": worker_url(WORKER_B_SERVICE_NAME),
            "splitSlot": runs.split_slot,
            "aNodes": nodes["main"],
            "bNodes": nodes["fork"],
            "bValidators": b_ranges,
            # Some ELs rewind block by block; give the deepest forks hours.
            "followTimeoutMinutes": 60 + (runs.fork_last_slot - runs.split_slot) // 32,
        },
    }
