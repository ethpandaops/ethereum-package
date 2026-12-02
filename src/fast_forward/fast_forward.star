constants = import_module("../package_io/constants.star")
static_files = import_module("../static_files/static_files.star")
vc_shared = import_module("../vc/vc_shared.star")

RETH_SERVICE_NAME = "ff-reth"
RETH_B_SERVICE_NAME = "ff-reth-b"
DRIP_SERVICE_NAME = "ff-drip"
CHECKPOINT_SERVICE_NAME = "ff-checkpoint"
ENGINE_PORT = 8551
CHECKPOINT_PORT = 5052
HANDOVER_ARTIFACT = "ff-handover"
CHAIN_ARTIFACT = "ff-chain"
# Branch B's manifest, summary, interchange and attesters, for the drip's watermark merge and the heal gates.
CHAIN_B_ARTIFACT = "ff-chain-b"
TAIL_ARTIFACT = "ff-chain-tail"
INSERT_REPORT_ARTIFACT = "ff-insert-report"
WATERMARK_ARTIFACT = "ff-watermark"
NIMBUS_HANDOVER_ARTIFACT = "ff-handover-nimbus"
DEFAULT_NIMBUS_IMAGE = "ethpandaops/nimbus-eth2:unstable"

# fast_forward.worker: one `timeskip serve` worker per builder EL; its API on WORKER_API_PORT, its checkpoint beacon
# API at the root of WORKER_BEACON_PORT.
WORKER_SERVICE_NAME = "ff-worker"
WORKER_B_SERVICE_NAME = "ff-worker-b"
WORKER_API_PORT = 5000
WORKER_BEACON_PORT = 5052
WORKER_CONFIG_DIR = "/config"
WORKER_DATA_DIR = "/data"
WORKER_EXPORT_DIR = "/data/export"

CHAIN_DIR = "/ff/chain"
CHAIN_B_DIR = "/ff/chain-b"
CHAIN_B_OUT_DIR = "/ff/chain-b-out"
HANDOVER_DIR = "/ff/handover"
TAIL_DIR = "/ff/tail"
REPORT_DIR = "/ff/report"
WATERMARK_DIR = "/ff/watermark"
SCRIPTS_DIR = "/ff-scripts"
GO_FILE = "/tmp/ff-handover-go"
# A "b" participant's validator client waits for this file, which the heal step creates.
HEAL_FILE = "/tmp/ff-heal"

# Slots generated past the wall clock, for the blocks published at their own slot times until handover.
GENERATE_AHEAD_SLOTS = 32
# Handover slot distance from the wall clock once every node holds the dripped head: watermark, VC start, warm-up.
HANDOVER_LEAD_SLOTS = 4
# Validator clients start this long before the handover slot, after the previous slot's attestations are due.
VC_LEAD_SECONDS = 6


def wall_slot_command(network_params, final_genesis_timestamp):
    return "$(( ($(date +%s) - {0}) / {1} ))".format(
        final_genesis_timestamp, network_params.seconds_per_slot
    )


# Generate GENERATE_AHEAD_SLOTS past the wall slot (an activating handover reaches further ahead), never past max_slot.
def generate_command(fast_forward, network_params, final_genesis_timestamp):
    # A long history takes many slots to insert, and the drip needs generated blocks past the handover.
    ahead = max_insert_gap(fast_forward)
    if fast_forward.handover_slot != None:
        ahead += fast_forward.handover_slot - fast_forward.genesis_slot
    command = "timeskip --ahead-slots={0}".format(ahead)
    if fast_forward.max_slot == None:
        return command
    return (
        "wall={0}; ".format(wall_slot_command(network_params, final_genesis_timestamp))
        + 'if [ "$wall" -gt {0} ]; then echo "fast_forward: launch overran, wall slot $wall is already past slot {0}, the last one to generate" >&2; exit 1; fi; '.format(
            fast_forward.max_slot
        )
        + command
        + " --max-slot={0}".format(fast_forward.max_slot)
    )


# Fails unless the generator's summary shows the target state requested by fast_forward.until.
def assert_target_command(fast_forward, summary_path):
    checks = {
        "activating": "s['head_slot'] >= {0}".format(fast_forward.target_slot),
        "activated": "s['head_slot'] >= {0}".format(fast_forward.target_slot),
        "justified": "int(s['finality_checkpoints']['current_justified']['epoch']) >= {0}".format(
            fast_forward.target_epoch
        ),
        "finalized": "int(s['finality_checkpoints']['finalized']['epoch']) >= {0}".format(
            fast_forward.target_epoch
        ),
    }
    script = "import json,sys; s=json.load(open('{0}')); ok={1}; print('timeskip target {2} {3}:', 'met' if ok else 'NOT met', 'head', s['head_slot'], s['finality_checkpoints']); sys.exit(0 if ok else 1)".format(
        summary_path,
        checks[fast_forward.state],
        fast_forward.state,
        fast_forward.target_epoch,
    )
    return 'python3 -c "{0}"'.format(script)


def new_handover(participants):
    has_nimbus_vc = False
    for participant in participants:
        if (
            participant.use_separate_vc
            and participant.vc_type == constants.VC_TYPE.nimbus
        ):
            has_nimbus_vc = True
    return struct(
        handover_artifact=WATERMARK_ARTIFACT,
        nimbus_artifact=NIMBUS_HANDOVER_ARTIFACT if has_nimbus_vc else None,
        wait_for_file=None,
    )


# A "b" participant's validator client stays off until the heal: B's keys only sign again once B's node follows A.
def handover_for(ff_handover, participant):
    if ff_handover == None or participant.ff_branch != "b":
        return ff_handover
    return struct(
        handover_artifact=ff_handover.handover_artifact,
        nimbus_artifact=ff_handover.nimbus_artifact,
        wait_for_file=HEAL_FILE,
    )


# Inclusive validator index ranges of the "a" and "b" participants; keys are assigned in participant order.
def branch_ranges(participants):
    ranges = {"a": [], "b": []}
    start = 0
    for participant in participants:
        if participant.validator_count > 0:
            ranges[participant.ff_branch].append(
                "{0}-{1}".format(start, start + participant.validator_count - 1)
            )
        start += participant.validator_count
    return ",".join(ranges["a"]), ",".join(ranges["b"])


def on_branch(items, participants, branch):
    return [
        item
        for item, participant in zip(items, participants)
        if participant.ff_branch == branch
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
            },
        ),
    )


def upload_scripts(plan):
    return plan.upload_files(
        src=static_files.FAST_FORWARD_SCRIPTS_DIRPATH, name="ff-scripts"
    )


def generator_command(
    fast_forward,
    network_params,
    final_genesis_timestamp,
    reth,
    validator_count,
    stop=None,
    output_dir=CHAIN_DIR,
    extra="",
):
    return (
        "("
        + (
            generate_command(fast_forward, network_params, final_genesis_timestamp)
            if stop == None
            else stop
        )
        + " --testnet-dir="
        + constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS
        + " --validator-count={0}".format(validator_count)
        + " --engine-url=http://{0}:{1}".format(reth.ip_address, ENGINE_PORT)
        + " --jwt-secret="
        + constants.JWT_MOUNT_PATH_ON_CONTAINER
        + " --output-dir="
        + output_dir
        + " --no-json"
        + extra
        + ")"
    )


# Generation takes about 10 ms per slot natively; leave room for a slower, shared Docker VM.
def generation_wait(fast_forward):
    return 600 + fast_forward.target_slot // 10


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


# Publishes the generated blocks up to the wall slot; the drip publishes the rest at their slot times.
def insert_command(
    network_params,
    final_genesis_timestamp,
    all_el_contexts,
    all_cl_contexts,
    report_dir,
    timeout,
    chain_dir=CHAIN_DIR,
    report_name="insert.json",
    until="",
    max_gap=None,
):
    return "python3 {0}/insert.py --chain {1} --report {2}/{8} --seconds-per-slot {3} {4}{9} --timeout {5} --el-confirm={6} {7}".format(
        SCRIPTS_DIR,
        chain_dir,
        report_dir,
        network_params.seconds_per_slot,
        "--until-slot={0}".format(
            wall_slot_command(network_params, final_genesis_timestamp)
        )
        if until == ""
        else until,
        timeout,
        el_confirm_nodes(all_cl_contexts),
        node_specs(all_el_contexts, all_cl_contexts),
        report_name,
        "" if max_gap == None else " --max-gap-slots={0}".format(max_gap),
    )


# Publishing a long history takes many slots of wall clock (a 72k-slot history took about 45 minutes, 225 slots,
# to generate and insert on three A nodes), and the drip publishes what the wall clock passed meanwhile before the
# handover. Both the generated lead and the allowed insert gap grow with the history.
def max_insert_gap(fast_forward):
    return max(GENERATE_AHEAD_SLOTS, fast_forward.target_slot // 128 + 32)


# history: checkpoint, before any beacon node starts. Generates the chain, feeds every EL its payloads
# up to the last finalized checkpoint while the generator runs, keeps the anchor plus the blocks after it,
# and serves the anchor as a beacon API for the beacon nodes' checkpoint sync.
def generate_checkpoint(
    plan,
    fast_forward,
    network_params,
    el_cl_data,
    jwt_file,
    all_el_contexts,
    participants,
    validator_count,
    final_genesis_timestamp,
):
    if fast_forward.worker:
        return generate_checkpoint_worker(
            plan,
            fast_forward,
            network_params,
            el_cl_data,
            jwt_file,
            all_el_contexts,
            participants,
            validator_count,
        )
    check_participants(participants)
    describe(plan, fast_forward)
    reth = add_reth(plan, fast_forward, el_cl_data, jwt_file)
    scripts = upload_scripts(plan)
    slots_per_epoch = 8 if network_params.preset == "minimal" else 32
    engines = " ".join(
        [
            "{0}=http://{1}:{2}".format(
                el.service_name, el.ip_addr, el.engine_rpc_port_num
            )
            for el in all_el_contexts
        ]
    )
    run = "\n".join(
        [
            "set -e",
            "mkdir -p {0} {1}".format(HANDOVER_DIR, TAIL_DIR),
            "echo gen_start=$(date +%s.%N) > " + HANDOVER_DIR + "/timing.txt",
            "python3 {0}/checkpoint.py feed --prune --chain {1} --jwt {2} --slots-per-epoch {3} --report {4}/feed.json {5} > {4}/feed.log 2>&1 &".format(
                SCRIPTS_DIR,
                CHAIN_DIR,
                constants.JWT_MOUNT_PATH_ON_CONTAINER,
                slots_per_epoch,
                HANDOVER_DIR,
                engines,
            ),
            "feeder=$!",
            "mkdir -p " + CHAIN_DIR,
            generator_command(
                fast_forward,
                network_params,
                final_genesis_timestamp,
                reth,
                validator_count,
            )
            + " || { kill $feeder; exit 1; }",
            assert_target_command(fast_forward, CHAIN_DIR + "/summary.json")
            + " || { kill $feeder; exit 1; }",
            "echo gen_end=$(date +%s.%N) >> " + HANDOVER_DIR + "/timing.txt",
            "wait $feeder || { cat " + HANDOVER_DIR + "/feed.log; exit 1; }",
            "cat {0}/feed.log".format(HANDOVER_DIR),
            "echo feed_end=$(date +%s.%N) >> " + HANDOVER_DIR + "/timing.txt",
            "python3 {0}/checkpoint.py tail --chain {1} --out {2}".format(
                SCRIPTS_DIR, CHAIN_DIR, TAIL_DIR
            ),
            "cp {0}/interchange.json {0}/summary.json {1}/".format(
                CHAIN_DIR, HANDOVER_DIR
            ),
            # The run's container stays until the enclave goes; drop the full history it no longer needs.
            "rm -rf " + CHAIN_DIR,
        ]
    )
    plan.run_sh(
        name="ff-generate-and-feed",
        description="Generating the fast-forward chain and feeding every EL up to its last finalized checkpoint",
        image=fast_forward.image,
        env_vars={
            "TIMESKIP_MNEMONIC": network_params.preregistered_validator_keys_mnemonic
        },
        files={
            constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: el_cl_data.files_artifact_uuid,
            constants.JWT_MOUNTPOINT_ON_CLIENTS: jwt_file,
            SCRIPTS_DIR: scripts,
        },
        run=run,
        store=[
            StoreSpec(src=HANDOVER_DIR, name=HANDOVER_ARTIFACT),
            StoreSpec(src=TAIL_DIR, name=TAIL_ARTIFACT),
        ],
        wait="{0}s".format(generation_wait(fast_forward)),
    )
    plan.remove_service(name=RETH_SERVICE_NAME)

    plan.add_service(
        name=CHECKPOINT_SERVICE_NAME,
        config=ServiceConfig(
            image=fast_forward.image,
            entrypoint=["python3"],
            cmd=[
                SCRIPTS_DIR + "/checkpoint.py",
                "serve",
                "--dir",
                TAIL_DIR,
                "--network-config",
                constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS,
                "--port",
                str(CHECKPOINT_PORT),
            ],
            files={
                constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: el_cl_data.files_artifact_uuid,
                TAIL_DIR: TAIL_ARTIFACT,
                SCRIPTS_DIR: scripts,
            },
            ports={
                "http": PortSpec(
                    number=CHECKPOINT_PORT,
                    transport_protocol="TCP",
                    application_protocol="http",
                    wait="30s",
                ),
            },
        ),
    )


# Publishes the generated chain up to the wall slot into every beacon node (history: full generates it here
# first; history: checkpoint only publishes the blocks after the anchor), drips the later blocks at their slot
# times, and picks the handover slot once every slow step is done.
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
    final_genesis_timestamp,
):
    if fast_forward.worker:
        chain_artifact, report_artifact = publish_worker(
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
    elif fast_forward.history == "checkpoint":
        plan.run_sh(
            name="ff-insert-tail",
            description="Publishing the blocks after the checkpoint anchor into every beacon node",
            image=fast_forward.image,
            files={
                CHAIN_DIR: TAIL_ARTIFACT,
                SCRIPTS_DIR: "ff-scripts",
            },
            run=" && ".join(
                [
                    "mkdir -p " + REPORT_DIR,
                    "echo insert_start=$(date +%s.%N) > " + REPORT_DIR + "/timing.txt",
                    insert_command(
                        network_params,
                        final_genesis_timestamp,
                        all_el_contexts,
                        all_cl_contexts,
                        REPORT_DIR,
                        600,
                    ),
                    "echo insert_end=$(date +%s.%N) >> " + REPORT_DIR + "/timing.txt",
                ]
            ),
            store=[StoreSpec(src=REPORT_DIR, name=INSERT_REPORT_ARTIFACT)],
            wait="15m",
        )
        chain_artifact = TAIL_ARTIFACT
        report_artifact = INSERT_REPORT_ARTIFACT
    elif fast_forward.partition != None:
        generate_partition(
            plan,
            fast_forward,
            network_params,
            el_cl_data,
            jwt_file,
            all_el_contexts,
            all_cl_contexts,
            participants,
            validator_count,
            final_genesis_timestamp,
        )
        chain_artifact = CHAIN_ARTIFACT
        report_artifact = HANDOVER_ARTIFACT
    else:
        check_participants(participants)
        describe(plan, fast_forward)
        reth = add_reth(plan, fast_forward, el_cl_data, jwt_file)
        upload_scripts(plan)
        # Every node imports every block; give slow importers room so the report shows the real cost.
        insert_timeout = max(300, fast_forward.target_slot)
        run = " && ".join(
            [
                "mkdir -p " + HANDOVER_DIR,
                "echo gen_start=$(date +%s.%N) > " + HANDOVER_DIR + "/timing.txt",
                generator_command(
                    fast_forward,
                    network_params,
                    final_genesis_timestamp,
                    reth,
                    validator_count,
                ),
                assert_target_command(fast_forward, CHAIN_DIR + "/summary.json"),
                "echo gen_end=$(date +%s.%N) >> " + HANDOVER_DIR + "/timing.txt",
                "cp {0}/interchange.json {0}/summary.json {1}/".format(
                    CHAIN_DIR, HANDOVER_DIR
                ),
                insert_command(
                    network_params,
                    final_genesis_timestamp,
                    all_el_contexts,
                    all_cl_contexts,
                    HANDOVER_DIR,
                    insert_timeout,
                    max_gap=max_insert_gap(fast_forward),
                ),
                "echo insert_end=$(date +%s.%N) >> " + HANDOVER_DIR + "/timing.txt",
                "rm -rf " + CHAIN_DIR + "/payloads",
            ]
        )
        plan.run_sh(
            name="ff-generate-and-insert",
            description="Generating the fast-forward chain and publishing it into every beacon node",
            image=fast_forward.image,
            env_vars={
                "TIMESKIP_MNEMONIC": network_params.preregistered_validator_keys_mnemonic
            },
            files={
                constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: el_cl_data.files_artifact_uuid,
                constants.JWT_MOUNTPOINT_ON_CLIENTS: jwt_file,
                SCRIPTS_DIR: "ff-scripts",
            },
            run=run,
            store=[
                StoreSpec(src=HANDOVER_DIR, name=HANDOVER_ARTIFACT),
                StoreSpec(src=CHAIN_DIR, name=CHAIN_ARTIFACT),
            ],
            wait="{0}s".format(generation_wait(fast_forward) + insert_timeout + 60),
        )
        # reth keeps gigabytes in its container layer and is not needed once the chain exists.
        plan.remove_service(name=RETH_SERVICE_NAME)
        chain_artifact = CHAIN_ARTIFACT
        report_artifact = HANDOVER_ARTIFACT

    # With a partition, the drip and the handover cover branch A's nodes only; B's nodes wait for the heal.
    a_el_contexts = on_branch(all_el_contexts, participants, "a")
    a_cl_contexts = on_branch(all_cl_contexts, participants, "a")
    if fast_forward.worker:
        drip_worker(
            plan,
            fast_forward,
            node_specs(a_el_contexts, a_cl_contexts),
            el_confirm_nodes(a_cl_contexts),
        )
    else:
        drip(
            plan,
            fast_forward,
            network_params,
            chain_artifact,
            report_artifact,
            node_specs(a_el_contexts, a_cl_contexts),
            el_confirm_nodes(a_cl_contexts),
        )

    # Teku starts gossip only on a sync-state change or a new peer while near the head; API import triggers neither.
    for ctx in all_cl_contexts:
        if ctx.client_name == constants.CL_TYPE.teku:
            plan.stop_service(name=ctx.beacon_service_name)
            plan.start_service(name=ctx.beacon_service_name)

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


# history: full with a partition. Two generators with identical flags share the prefix up to the split slot; then
# A's validators build branch A (generated past the wall clock like the default path) and B's build branch B for
# b_epochs. Each branch is published only into its own nodes; B's nodes then sit on B, isolated, until the heal.
def generate_partition(
    plan,
    fast_forward,
    network_params,
    el_cl_data,
    jwt_file,
    all_el_contexts,
    all_cl_contexts,
    participants,
    validator_count,
    final_genesis_timestamp,
):
    check_participants(participants)
    describe(plan, fast_forward)
    partition = fast_forward.partition
    a_ranges, b_ranges = branch_ranges(participants)
    if a_ranges == "" or b_ranges == "":
        fail(
            "fast_forward.partition needs validators on both branches (ff_branch: a and b)"
        )
    plan.print(
        "fast_forward.partition: split at slot {0}; A validators {1}, B validators {2}; B runs to slot {3}".format(
            partition.split_slot, a_ranges, b_ranges, partition.b_last_slot
        )
    )
    reth = add_reth(plan, fast_forward, el_cl_data, jwt_file)
    reth_b = add_reth(plan, fast_forward, el_cl_data, jwt_file, RETH_B_SERVICE_NAME)
    upload_scripts(plan)
    split = " --split-slot={0}".format(partition.split_slot)
    a_els, a_cls = (
        on_branch(all_el_contexts, participants, "a"),
        on_branch(all_cl_contexts, participants, "a"),
    )
    b_els, b_cls = (
        on_branch(all_el_contexts, participants, "b"),
        on_branch(all_cl_contexts, participants, "b"),
    )
    insert_timeout = max(300, fast_forward.target_slot)
    # B first: with no finality, every block makes fork choice walk and persist the whole unpruned proto-array,
    # so B's generation time grows with the square of its length and can far exceed A's. A then starts with a fresh
    # wall clock, so its blocks still reach past the handover; B's insert runs alongside A's generation.
    b_insert = insert_command(
        network_params,
        final_genesis_timestamp,
        b_els,
        b_cls,
        HANDOVER_DIR,
        insert_timeout,
        chain_dir=CHAIN_B_DIR,
        report_name="insert-b.json",
        # B ends before the wall clock and its nodes have no validators yet, so there is no handover gap to check.
        until="--no-gap-check",
    )
    run = "\n".join(
        [
            "set -e",
            "mkdir -p {0} {1} {2}".format(HANDOVER_DIR, CHAIN_DIR, CHAIN_B_OUT_DIR),
            "echo gen_b_start=$(date +%s.%N) > " + HANDOVER_DIR + "/timing.txt",
            generator_command(
                fast_forward,
                network_params,
                final_genesis_timestamp,
                reth_b,
                validator_count,
                stop="timeskip --until-slot={0}".format(partition.b_last_slot),
                output_dir=CHAIN_B_DIR,
                extra=split + " --proposers=" + b_ranges + " --expect-prefix-finality",
            )
            + " > {0}/generate-b.log 2>&1 || {{ tail -n 50 {0}/generate-b.log; exit 1; }}".format(
                HANDOVER_DIR
            ),
            "tail -n 3 {0}/generate-b.log".format(HANDOVER_DIR),
            "echo gen_b_end=$(date +%s.%N) >> " + HANDOVER_DIR + "/timing.txt",
            "( "
            + b_insert
            + " > {0}/insert-b.log 2>&1; echo insert_b_end=$(date +%s.%N) >> {0}/timing.txt ) &".format(
                HANDOVER_DIR
            ),
            "insert_b=$!",
            "echo gen_start=$(date +%s.%N) >> " + HANDOVER_DIR + "/timing.txt",
            generator_command(
                fast_forward,
                network_params,
                final_genesis_timestamp,
                reth,
                validator_count,
                extra=split + " --proposers=" + a_ranges,
            )
            + " || { kill $insert_b; exit 1; }",
            assert_target_command(fast_forward, CHAIN_DIR + "/summary.json")
            + " || { kill $insert_b; exit 1; }",
            "echo gen_end=$(date +%s.%N) >> " + HANDOVER_DIR + "/timing.txt",
            "cp {0}/interchange.json {0}/summary.json {1}/".format(
                CHAIN_DIR, HANDOVER_DIR
            ),
            insert_command(
                network_params,
                final_genesis_timestamp,
                a_els,
                a_cls,
                HANDOVER_DIR,
                insert_timeout,
                max_gap=max_insert_gap(fast_forward),
            ),
            "echo insert_end=$(date +%s.%N) >> " + HANDOVER_DIR + "/timing.txt",
            "wait $insert_b || true",
            "cat {0}/insert-b.log".format(HANDOVER_DIR),
            "grep -q '^ff-insert: all' {0}/insert-b.log".format(HANDOVER_DIR),
            "cp {0}/manifest.json {0}/summary.json {0}/interchange.json {0}/attesters.json {1}/".format(
                CHAIN_B_DIR, CHAIN_B_OUT_DIR
            ),
            "rm -rf {0} {1}/payloads".format(CHAIN_B_DIR, CHAIN_DIR),
        ]
    )
    plan.run_sh(
        name="ff-generate-and-insert",
        description="Generating branches A and B and publishing each into its own beacon nodes",
        image=fast_forward.image,
        env_vars={
            "TIMESKIP_MNEMONIC": network_params.preregistered_validator_keys_mnemonic
        },
        files={
            constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS: el_cl_data.files_artifact_uuid,
            constants.JWT_MOUNTPOINT_ON_CLIENTS: jwt_file,
            SCRIPTS_DIR: "ff-scripts",
        },
        run=run,
        store=[
            StoreSpec(src=HANDOVER_DIR, name=HANDOVER_ARTIFACT),
            StoreSpec(src=CHAIN_DIR, name=CHAIN_ARTIFACT),
            StoreSpec(src=CHAIN_B_OUT_DIR, name=CHAIN_B_ARTIFACT),
        ],
        wait="{0}s".format(generation_wait(fast_forward) + 2 * insert_timeout + 60),
    )
    plan.remove_service(name=RETH_SERVICE_NAME)
    plan.remove_service(name=RETH_B_SERVICE_NAME)


# Publishes the generated blocks after the inserted history at their slot times, in the background until handover.
def drip(
    plan,
    fast_forward,
    network_params,
    chain_artifact,
    report_artifact,
    nodes,
    el_confirm,
):
    files = {
        CHAIN_DIR: chain_artifact,
        REPORT_DIR: report_artifact,
        SCRIPTS_DIR: "ff-scripts",
    }
    merge = ""
    if fast_forward.partition != None:
        files[CHAIN_B_DIR] = CHAIN_B_ARTIFACT
        merge = " --merge-interchange {0}/interchange.json".format(CHAIN_B_DIR)
    plan.add_service(
        name=DRIP_SERVICE_NAME,
        config=ServiceConfig(
            image=fast_forward.image,
            files=files,
            entrypoint=["sh", "-c"],
            cmd=[
                "exec python3 -u {0}/drip.py --chain {1} --history-head $(python3 -c \"import json; print(json.load(open('{2}/insert.json'))['head_slot'])\") --out {3} --seconds-per-slot {4} --go-file {5} --lead-slots {6} --vc-lead-seconds {7} --el-confirm={8}{9}{11} {10}".format(
                    SCRIPTS_DIR,
                    CHAIN_DIR,
                    REPORT_DIR,
                    WATERMARK_DIR,
                    network_params.seconds_per_slot,
                    GO_FILE,
                    HANDOVER_LEAD_SLOTS,
                    VC_LEAD_SECONDS,
                    el_confirm,
                    ""
                    if fast_forward.handover_slot == None
                    else " --handover-slot {0}".format(fast_forward.handover_slot),
                    nodes,
                    merge,
                )
            ],
        ),
    )


# Once every slow step is done, the drip picks the handover slot and writes the watermark for it.
def choose_handover_slot(plan, fast_forward):
    plan.exec(
        service_name=DRIP_SERVICE_NAME,
        recipe=ExecRecipe(command=["touch", GO_FILE]),
    )
    result = plan.wait(
        service_name=DRIP_SERVICE_NAME,
        recipe=ExecRecipe(command=["cat", WATERMARK_DIR + "/status"]),
        field="code",
        assertion="==",
        target_value=0,
        timeout="6m",
    )
    plan.verify(
        value=result["output"],
        assertion="==",
        target_value="ok",
        description="fast_forward handover: see the ff-drip service log",
    )
    if fast_forward.worker:
        # The watermark at the handover slot; with a partition, merged with B's, whose keys sign again after the heal.
        sources = [
            '"{0}/v1/interchange?through_slot=$FF_HANDOVER_SLOT"'.format(
                worker_url(WORKER_SERVICE_NAME)
            )
        ]
        if fast_forward.partition != None:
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
    files[SCRIPTS_DIR] = "ff-scripts"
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


# What the finished run must show before its worker reports ready: the target state requested by fast_forward.until.
def worker_expect(fast_forward):
    if fast_forward.state in ("activating", "activated"):
        return ["head_slot: {0}".format(fast_forward.target_slot)]
    return [
        "{0}_epoch: {1}".format(fast_forward.state, fast_forward.target_epoch),
    ]


# Generates past the wall clock like generate_command: GENERATE_AHEAD_SLOTS or more, never past max_slot.
def worker_wall_clock_stop(fast_forward):
    ahead = max_insert_gap(fast_forward)
    if fast_forward.handover_slot != None:
        ahead += fast_forward.handover_slot - fast_forward.genesis_slot
    stop = ["ahead_slots: {0}".format(ahead)]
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
    lines = [
        "testnet_dir: " + constants.GENESIS_DATA_MOUNTPOINT_ON_CLIENTS,
        "validator_count: {0}".format(validator_count),
        # A service name: a runtime IP would not render inside the template.
        "engine_url: http://{0}:{1}".format(reth.name, ENGINE_PORT),
        "jwt_secret: " + constants.JWT_MOUNT_PATH_ON_CONTAINER,
        "data_dir: " + WORKER_DATA_DIR,
        "api_port: {0}".format(WORKER_API_PORT),
        "beacon_port: {0}".format(WORKER_BEACON_PORT),
        "stop:",
    ]
    lines += ["  " + line for line in stop]
    lines.append("expect:")
    lines += ["  " + line for line in expect]
    if split != None:
        lines.append("split:")
        lines += ["  " + line for line in split]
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


# A run's manifest, summary and watermarks as a files artifact, for the partition heal script.
def export_run(plan, name, artifact):
    plan.exec(
        service_name=name,
        recipe=ExecRecipe(
            command=[
                "sh",
                "-c",
                "mkdir -p {0} && cp {1}/run/manifest.json {1}/run/summary.json {1}/run/interchange.json {1}/run/attesters.json {0}/".format(
                    WORKER_EXPORT_DIR, WORKER_DATA_DIR
                ),
            ]
        ),
    )
    plan.store_service_files(service_name=name, src=WORKER_EXPORT_DIR, name=artifact)


def replay_command(worker, nodes, el_confirm, args):
    return "timeskip replay-beacon --worker {0} {1} --el-confirm={2} {3}".format(
        worker, args, el_confirm, nodes
    )


# history: checkpoint with a worker, before any beacon node starts: the worker generates the chain while
# feed-engine streams its payloads into every EL up to the anchor; the beacon nodes then checkpoint-sync from the
# worker's beacon port.
def generate_checkpoint_worker(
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


# fast_forward.worker: publishes the generated history into the beacon nodes up to the wall slot (history: full
# generates it here first, B before A with a partition) with replay-beacon bursts.
def publish_worker(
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
        return TAIL_ARTIFACT, INSERT_REPORT_ARTIFACT

    check_participants(participants)
    describe(plan, fast_forward)
    partition = fast_forward.partition
    a_split = None
    if partition != None:
        a_ranges, b_ranges = branch_ranges(participants)
        if a_ranges == "" or b_ranges == "":
            fail(
                "fast_forward.partition needs validators on both branches (ff_branch: a and b)"
            )
        plan.print(
            "fast_forward.partition: split at slot {0}; A validators {1}, B validators {2}; B runs to slot {3}".format(
                partition.split_slot, a_ranges, b_ranges, partition.b_last_slot
            )
        )
        a_split = [
            "slot: {0}".format(partition.split_slot),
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
            ["until_slot: {0}".format(partition.b_last_slot)],
            [],
            split=[
                "slot: {0}".format(partition.split_slot),
                'proposers: "{0}"'.format(b_ranges),
                "expect_prefix_finality: true",
            ],
        )
        wait_for_worker(plan, fast_forward, WORKER_B_SERVICE_NAME)
        plan.remove_service(name=RETH_B_SERVICE_NAME)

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
    if partition != None:
        # B's nodes take B while A generates; B ends before the wall clock and its nodes have no validators yet.
        b_els = on_branch(all_el_contexts, participants, "b")
        b_cls = on_branch(all_cl_contexts, participants, "b")
        plan.run_sh(
            name="ff-insert-b",
            description="Publishing branch B into its own beacon nodes",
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
        export_run(plan, WORKER_B_SERVICE_NAME, CHAIN_B_ARTIFACT)
    wait_for_worker(plan, fast_forward, WORKER_SERVICE_NAME)
    plan.remove_service(name=RETH_SERVICE_NAME)

    a_els = on_branch(all_el_contexts, participants, "a")
    a_cls = on_branch(all_cl_contexts, participants, "a")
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
    export_run(plan, WORKER_SERVICE_NAME, CHAIN_ARTIFACT)
    return CHAIN_ARTIFACT, HANDOVER_ARTIFACT


# fast_forward.worker: replay-beacon publishes the blocks after every node's head at their slot times, in the
# background until the handover slot, which it picks once the go file exists.
def drip_worker(plan, fast_forward, nodes, el_confirm):
    args = "--slot-time --handover-lead-slots {0} --vc-lead-seconds {1} --go-file {2} --out {3} --keep-alive".format(
        HANDOVER_LEAD_SLOTS, VC_LEAD_SECONDS, GO_FILE, WATERMARK_DIR
    )
    if fast_forward.handover_slot != None:
        args += " --handover-slot {0}".format(fast_forward.handover_slot)
    plan.add_service(
        name=DRIP_SERVICE_NAME,
        config=ServiceConfig(
            image=fast_forward.image,
            entrypoint=["sh", "-c"],
            cmd=[
                "exec "
                + replay_command(
                    worker_url(WORKER_SERVICE_NAME), nodes, el_confirm, args
                )
            ],
        ),
    )
