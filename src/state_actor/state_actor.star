shared_utils = import_module("../shared_utils/shared_utils.star")
static_files = import_module("../static_files/static_files.star")
constants = import_module("../package_io/constants.star")

# state-actor (https://github.com/ethereum/state-actor) writes an EL client's
# database directly, with its own genesis block on top of synthetic state.
#
# The databases are too large to pass around as files artifacts, so:
#   1. One state-actor run, with the fast geth writer, gives the state root.
#      The CL genesis is built on the genesis block with that root.
#   2. Before the ELs start, a state-actor service per EL writes the client's
#      database straight into the EL's persistent datadir and checks that it
#      wrote the same root. Every writer produces the same state for the same
#      spec, seed and target size.
#   3. Each EL boots from its database with the network's chain config.

GENESIS_BLOCK_DIRPATH = "/state-actor-block"
GENESIS_BLOCK_FILEPATH = GENESIS_BLOCK_DIRPATH + "/latest_block.json"

SCRIPTS_DIRPATH = "/state-actor-scripts"
INPUT_DIRPATH = "/state-actor-input"
DATA_DIRPATH = "/data"
MANIFEST_FILENAME = "state-actor-manifest.json"
# Written into the datadir once the database is complete
ROOT_FILENAME = ".state-actor-root"
# What the database in the datadir was generated from
KEY_FILENAME = ".state-actor-key"

# Where each client's database goes inside its datadir
DB_PATHS = {
    # geth appends geth/chaindata to its --datadir
    constants.EL_TYPE.geth: DATA_DIRPATH + "/geth/chaindata",
    # nethermind's default Init.BaseDbPath
    constants.EL_TYPE.nethermind: DATA_DIRPATH + "/db",
    constants.EL_TYPE.reth: DATA_DIRPATH,
    constants.EL_TYPE.besu: DATA_DIRPATH,
    constants.EL_TYPE.ethrex: DATA_DIRPATH,
    constants.EL_TYPE.erigon: DATA_DIRPATH,
    constants.EL_TYPE.nimbus: DATA_DIRPATH,
}

# Mount paths on the EL containers
EL_CHAIN_CONFIG_MOUNT_DIRPATH = "/state-actor-chain-config"
EL_TOOLS_MOUNT_DIRPATH = "/state-actor-tools"

# libmdbx release that writes erigon's chain config; the one state-actor's
# erigon writer uses.
MDBX_GO_VERSION = "0.40.1"
MDBX_BUILD_IMAGE = "alpine:3.22"

GENERATION_TIMEOUT = "6h"


def enabled(state_actor_params):
    return state_actor_params.enabled


# The fork state-actor writes the genesis at: the latest one active at genesis.
# Later forks come from the package's chain config at boot.
def genesis_fork(network_params):
    if network_params.gloas_fork_epoch == 0:
        return "amsterdam"
    if network_params.fulu_fork_epoch == 0:
        return "osaka"
    return "prague"


# Prepares the state-actor input, computes the state root and builds the
# genesis block the CL genesis must use. genesis_files are the files the
# genesis generator runs with.
def generate(
    plan,
    genesis_generator_image,
    genesis_files,
    state_actor_params,
    network_params,
    tolerations,
    node_selectors,
):
    scripts = plan.upload_files(
        src=static_files.STATE_ACTOR_SCRIPTS_DIRPATH, name="state-actor-scripts"
    )
    user_spec = plan.render_templates(
        {
            "spec.json": shared_utils.new_template_and_data(
                "{{ .Spec }}", {"Spec": json.encode(state_actor_params.spec)}
            )
        },
        "state-actor-user-spec",
    )

    files = dict(genesis_files)
    files[SCRIPTS_DIRPATH] = scripts
    files["/user-spec"] = user_spec
    state_actor_input = plan.run_sh(
        name="state-actor-prepare-input",
        description="Converting the EL genesis into state-actor input",
        image=genesis_generator_image,
        run="cp /opt/values.env /config/values.env && ./entrypoint.sh el && bash {0}/prepare_input.sh /data/metadata/genesis.json /user-spec/spec.json {1} {2}".format(
            SCRIPTS_DIRPATH, genesis_fork(network_params), INPUT_DIRPATH
        ),
        files=files,
        store=[StoreSpec(src=INPUT_DIRPATH, name="state-actor-input")],
        tolerations=tolerations,
        node_selectors=node_selectors,
    ).files_artifacts[0]

    state_root = plan.run_sh(
        name="state-actor-state-root",
        description="Computing the genesis state root with state-actor",
        image=state_actor_params.images[constants.EL_TYPE.geth],
        # Only the root is needed: delete the database, which Kurtosis would
        # keep in the stopped container, a whole extra copy of the state.
        run=_generate_cmd(
            constants.EL_TYPE.geth, state_actor_params, network_params, "/tmp"
        )
        + " && rm -rf "
        + DATA_DIRPATH,
        files={INPUT_DIRPATH: state_actor_input},
        wait=None,
        tolerations=tolerations,
        node_selectors=node_selectors,
    ).output

    genesis_block = plan.run_sh(
        name="state-actor-genesis-block",
        description="Building the genesis block state-actor writes",
        image=genesis_generator_image,
        run="mkdir -p {0} && jq --arg root {1} '{{result: (. + {{stateRoot: $root}})}}' {2}/header.json > {3} && cat {3}".format(
            GENESIS_BLOCK_DIRPATH,
            state_root,
            INPUT_DIRPATH,
            GENESIS_BLOCK_FILEPATH,
        ),
        files={INPUT_DIRPATH: state_actor_input},
        store=[StoreSpec(src=GENESIS_BLOCK_DIRPATH, name="state-actor-genesis-block")],
        tolerations=tolerations,
        node_selectors=node_selectors,
    ).files_artifacts[0]

    return struct(
        scripts=scripts,
        input=state_actor_input,
        state_root=state_root,
        genesis_block=genesis_block,
    )


# Shell command that writes the el_type database into the datadir mounted at
# DATA_DIRPATH, logging to log_dir, and prints only the state root. On failure
# it prints state-actor's log to stderr. archive adds the archive-mode metadata,
# which leaves the state root unchanged.
def _generate_cmd(el_type, state_actor_params, network_params, log_dir, archive=False):
    cmd = [
        "state-actor",
        "--client=" + el_type,
        "--db=" + DB_PATHS[el_type],
        "--spec={0}/spec.json".format(INPUT_DIRPATH),
        "$(cat {0}/args)".format(INPUT_DIRPATH),
        "--fork=" + genesis_fork(network_params),
        "--seed={0}".format(state_actor_params.seed),
    ]
    if state_actor_params.target_size != "":
        cmd.append("--target-size=" + state_actor_params.target_size)
    if archive:
        cmd.append("--archive")
    cmd.extend(state_actor_params.extra_args)

    # state-actor writes the manifest next to the database, or into the datadir
    # for geth
    manifest = (
        (DATA_DIRPATH if el_type == constants.EL_TYPE.geth else DB_PATHS[el_type])
        + "/"
        + MANIFEST_FILENAME
    )
    return "{0} > {1}/state-actor.log 2>&1 || {{ cat {1}/state-actor.log >&2; exit 1; }}; grep -o '\"state_root\": *\"0x[0-9a-f]*\"' {2} | grep -o '0x[0-9a-f]*' | tr -d '\\n'".format(
        " ".join(cmd), log_dir, manifest
    )


# Command that aligns genesis.json with the header state-actor writes, so clients
# that hash the genesis header from genesis.json get state-actor's genesis hash.
def align_genesis_json_cmd(genesis_json):
    return 'jq \'.nonce = "0x0" | .extraData = (if (.extraData // "") == "" then "0x" else .extraData end) | .baseFeePerGas = "0x3b9aca00"\' {0} > {0}.tmp && mv {0}.tmp {0}'.format(
        genesis_json
    )


# Returns what the EL launchers need to generate and boot from the state-actor
# databases.
def new_el_boot_data(
    plan,
    genesis_generator_image,
    generated,
    state_actor_params,
    network_params,
    el_cl_genesis_artifact,
    el_types,
    tolerations,
    node_selectors,
):
    chain_config = plan.run_sh(
        name="state-actor-chain-config",
        description="Encoding the chain config for the state-actor databases",
        image=genesis_generator_image,
        run="bash {0}/chain_config.sh /network-configs /chain-config".format(
            SCRIPTS_DIRPATH
        ),
        files={
            SCRIPTS_DIRPATH: generated.scripts,
            "/network-configs": el_cl_genesis_artifact,
        },
        store=[StoreSpec(src="/chain-config", name="state-actor-chain-config")],
        tolerations=tolerations,
        node_selectors=node_selectors,
    ).files_artifacts[0]

    tools = None
    if constants.EL_TYPE.erigon in el_types:
        # erigon has no command to change a stored value, so its launcher writes
        # the chain config with libmdbx's mdbx_load.
        tools = plan.run_sh(
            name="state-actor-build-mdbx-load",
            description="Building mdbx_load to write erigon's chain config",
            image=MDBX_BUILD_IMAGE,
            run="apk add -q --no-cache build-base linux-headers && wget -qO- https://github.com/erigontech/mdbx-go/archive/refs/tags/v{0}.tar.gz | tar xz -C /tmp && mkdir -p /tools && cd /tmp/mdbx-go-{0}/libmdbx && gcc -O2 -static -o /tools/mdbx_load mdbx_load.c mdbx.c -lpthread".format(
                MDBX_GO_VERSION
            ),
            store=[StoreSpec(src="/tools", name="state-actor-tools")],
            tolerations=tolerations,
            node_selectors=node_selectors,
        ).files_artifacts[0]

    return struct(
        params=state_actor_params,
        network_params=network_params,
        input=generated.input,
        state_root=generated.state_root,
        chain_config=chain_config,
        tools=tools,
    )


# Writes each EL's database into its datadir volume. nodes are structs with
# service_name, el_type, datadir (the EL's persistent datadir Directory),
# tolerations and node_selectors.
def generate_el_databases(plan, state_actor_data, nodes):
    configs = {}
    for node in nodes:
        configs["state-actor-" + node.service_name] = ServiceConfig(
            image=state_actor_data.params.images[node.el_type],
            entrypoint=["sh", "-c"],
            # A datadir keeps its database only while it was generated from the
            # same input and holds the expected state root: a rerun has a new
            # genesis timestamp, and a failed attempt or a different root leaves
            # no key. Otherwise the datadir is wiped and written again.
            # state-actor's log goes to the service logs on failure.
            cmd=[
                'key="$STATE_ACTOR_KEY $STATE_ACTOR_ROOT $(cat {3}/args {3}/spec.json | md5sum)"; if [ "$(cat {0}/{4} 2>/dev/null)" != "$key" ]; then find {0} -mindepth 1 -delete; ({2}) > {0}/{1}.tmp && [ -s {0}/{1}.tmp ] && mv {0}/{1}.tmp {0}/{1} || printf failed > {0}/{1}; if [ "$(cat {0}/{1})" = "$STATE_ACTOR_ROOT" ]; then printf %s "$key" > {0}/{4}; fi; fi; exec tail -f /dev/null'.format(
                    DATA_DIRPATH,
                    ROOT_FILENAME,
                    _generate_cmd(
                        node.el_type,
                        state_actor_data.params,
                        state_actor_data.network_params,
                        DATA_DIRPATH,
                        node.archive,
                    ),
                    INPUT_DIRPATH,
                    KEY_FILENAME,
                )
            ],
            env_vars={
                "STATE_ACTOR_KEY": json.encode(
                    [
                        state_actor_data.params.images[node.el_type],
                        node.el_type,
                        genesis_fork(state_actor_data.network_params),
                        state_actor_data.params.seed,
                        state_actor_data.params.target_size,
                        state_actor_data.params.extra_args,
                        node.archive,
                    ]
                ),
                # The root every datadir is checked against, which the geth
                # image computes
                "STATE_ACTOR_ROOT": state_actor_data.state_root,
            },
            files={
                DATA_DIRPATH: node.datadir,
                INPUT_DIRPATH: state_actor_data.input,
            },
            tolerations=node.tolerations,
            node_selectors=node.node_selectors,
        )
    if len(configs) == 0:
        return

    plan.add_services(configs)
    for name in configs:
        # Check the exit code, since a failed exec still has output
        plan.wait(
            service_name=name,
            recipe=ExecRecipe(
                command=["test", "-s", "{0}/{1}".format(DATA_DIRPATH, ROOT_FILENAME)]
            ),
            field="code",
            assertion="==",
            target_value=0,
            timeout=GENERATION_TIMEOUT,
            description="Waiting for {0} to write its database".format(name),
        )
        result = plan.exec(
            service_name=name,
            recipe=ExecRecipe(
                command=["cat", "{0}/{1}".format(DATA_DIRPATH, ROOT_FILENAME)]
            ),
            description="Reading the state root {0} wrote".format(name),
        )
        # "failed" when state-actor failed; its log is in the service logs, and
        # rerunning the package wipes the datadir and tries again
        plan.verify(
            value=result["output"],
            assertion="==",
            target_value=state_actor_data.state_root,
            description="Checking {0} wrote the genesis state root".format(name),
        )
        plan.remove_service(name)


# Returns the shell commands to run before a geth or erigon EL with datadir
# datadir starts, mounting what they need into files. The other clients only
# need a flag.
def mount_el_data(files, state_actor_data, el_type, datadir):
    # Replace the chain config state-actor stored, which only has the forks
    # active at genesis, with the network's fork and blob schedule.
    if el_type == constants.EL_TYPE.geth:
        files[EL_CHAIN_CONFIG_MOUNT_DIRPATH] = state_actor_data.chain_config
        return "geth db put --datadir={0} $(cat {1}/geth-key) $(cat {1}/geth-value)".format(
            datadir, EL_CHAIN_CONFIG_MOUNT_DIRPATH
        )
    if el_type == constants.EL_TYPE.erigon:
        files[EL_CHAIN_CONFIG_MOUNT_DIRPATH] = state_actor_data.chain_config
        files[EL_TOOLS_MOUNT_DIRPATH] = state_actor_data.tools
        return (
            "{0}/mdbx_load -q -s Config -f {1}/erigon-config.dump {2}/chaindata".format(
                EL_TOOLS_MOUNT_DIRPATH, EL_CHAIN_CONFIG_MOUNT_DIRPATH, datadir
            )
        )
