

# Submitting ORCA Jobs

HPCForge provides `submit_orca`, a utility for submitting ORCA quantum-chemistry calculations to a Slurm-managed HPC cluster. It reads a YAML job description, configures the ORCA software environment, and delegates job submission to HPCForge's `runslurm` utility.

## 1. Prerequisites

Before submitting a job, ensure that:

- ORCA is installed and available through the HPCForge module system.
- The required ORCA version is available.
- Your ORCA input file and any auxiliary files are accessible from the job's working directory.
- The requested resources are compatible with the cluster's Slurm configuration.

## 2. Prepare the ORCA Input

Create an ORCA input file, for example `tadf-opt.inp`.

```text
! PBE0 def2-TZVP D3BJ TightSCF Opt

%pal
  nprocs 8
end

%maxcore 4000

* xyz 0 1
  ...
*
```

Replace the placeholder coordinates with your molecular structure. Adjust the computational method, basis set, charge, multiplicity, and parallel settings as required.

In this example, ORCA is configured to use eight processes with a nominal `%maxcore` allowance of 4000 MB per process.

## 3. Create the Job Description

Create a YAML file named `tadf-opt.yaml`:

```yaml
name: tadf-opt

code: orca
version: "6.1.1"

input: tadf-opt.inp

resources:
  ntasks: 8
  memory: 32G
  time: "24:00:00"
```

### Configuration options

| Field | Description | Default |
|---|---|---|
| `name` | Slurm job name | `orca` |
| `code` | Application identifier; must be `orca` | Required |
| `version` | ORCA module version | Required |
| `input` | ORCA input filename | Required |
| `resources.ntasks` | Number of Slurm tasks | `8` |
| `resources.memory` | Requested memory | `32G` |
| `resources.time` | Walltime limit | `01:00:00` |

The ORCA version must be specified explicitly. The resource defaults apply when the corresponding values are omitted.

## 4. Preview the Submission

Before submitting, inspect the generated Slurm script:

```bash
submit_orca tadf-opt.yaml --dry-run
```

This passes the `--dry-run` option to `runslurm`. Review the resulting script to verify the resource requests and software environment setup.

A dry run does not guarantee that the calculation will execute successfully.

## 5. Submit the Job

Submit the calculation with:

```bash
submit_orca tadf-opt.yaml
```

HPCForge configures the environment by sourcing its `config.sh`, purging existing modules, initializing the Core module hierarchy, and loading the requested ORCA module chain.

The ORCA executable is then invoked with the specified input file.

### Override resource settings

You can override resource values without modifying the YAML file.

**Use 16 tasks:**

```bash
submit_orca tadf-opt.yaml --ntasks 16
```

**Request 64 GB of memory:**

```bash
submit_orca tadf-opt.yaml --memory 64G
```

**Allow 48 hours of walltime:**

```bash
submit_orca tadf-opt.yaml --time 48:00:00
```

**Combine overrides:**

```bash
submit_orca tadf-opt.yaml \
    --ntasks 16 \
    --memory 64G \
    --time 48:00:00
```

Command-line overrides take precedence over the corresponding YAML settings for that submission. They do not modify the YAML file.

## 6. Configure CPU and Memory Correctly

### CPU allocation

The `resources.ntasks` value should be consistent with ORCA's internal parallel configuration.

For example, if the YAML requests eight tasks, the ORCA input would normally contain:

```text
%pal
  nprocs 8
end
```

If you override the task count, update the ORCA input accordingly. `submit_orca` does not automatically change `%pal` or other settings in the input file.

### Memory allocation

Two settings must be considered together:

- `resources.memory` specifies the memory request passed to the Slurm submission utility.
- `%maxcore` specifies ORCA's per-process memory allowance in MB.

For example, `%maxcore 4000` with eight processes corresponds to a nominal aggregate allowance of approximately 32,000 MB. Actual memory use may be higher because of additional program overhead and other allocations.

Do not assume that `%maxcore` and the Slurm memory request have identical accounting semantics. Check how your cluster interprets the memory request and leave a sufficient safety margin.

### Walltime

Set the walltime according to the expected duration of the calculation. A job that exceeds its allocation may be terminated by Slurm.

## 7. Monitor the Job

List your queued and running jobs:

```bash
squeue -u "$USER"
```

Inspect a particular job:

```bash
scontrol show job JOB_ID
```

Replace `JOB_ID` with the actual Slurm job ID.

Check the output and error logs configured by the generated Slurm script to diagnose failed calculations. Log filenames and working-directory behavior depend on the `runslurm` configuration.

## 8. Troubleshooting

| Problem | What to check |
|---|---|
| YAML file not found | Check the filename and path supplied to `submit_orca`. |
| Missing required field | Ensure `code`, `input`, and `version` are specified. |
| Unsupported code | Set `code: orca`. |
| ORCA module unavailable | Check the requested version and installed module names. |
| Input file cannot be opened | Check the working directory and input path. |
| Job remains pending | Inspect the Slurm job state and pending reason. |
| Job runs out of memory | Review the Slurm memory request and `%maxcore`. |
| Parallel execution fails | Check the relationship between `ntasks` and `%pal nprocs`. |
| Job exceeds its time limit | Review the walltime and calculation requirements. |

## 9. Command Summary

| Purpose | Command |
|---|---|
| Submit a job | `submit_orca tadf-opt.yaml` |
| Preview submission | `submit_orca tadf-opt.yaml --dry-run` |
| Override task count | `submit_orca tadf-opt.yaml --ntasks 16` |
| Override memory | `submit_orca tadf-opt.yaml --memory 64G` |
| Override walltime | `submit_orca tadf-opt.yaml --time 48:00:00` |
| List jobs | `squeue -u "$USER"` |
| Inspect a job | `scontrol show job JOB_ID` |

For additional command-line options, run `submit_orca --help`.
