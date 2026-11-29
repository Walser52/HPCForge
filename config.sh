#!/usr/bin/env bash

##############################################################################
# HPC Build Configuration
#
# This file contains:
#
#   1. Global configuration variables
#   2. Default software versions
#   3. Installation directory layout
#   4. Common helper functions used by installer scripts
#
# Installer scripts should source this file rather than redefining paths
# or helper functions.
#
##############################################################################

##############################################################################
# Software layout
##############################################################################

SOFTWARE_ROOT="/mnt/software"

PREFIX="$SOFTWARE_ROOT/apps"
DOWNLOAD="$SOFTWARE_ROOT/downloads"
BUILD="$SOFTWARE_ROOT/build"
MODULES="$SOFTWARE_ROOT/modules"
SRC="$SOFTWARE_ROOT/sources"


##############################################################################
# Shell behaviour
##############################################################################

set -euo pipefail

# trap 'echo "Error in ${BASH_SOURCE[1]:-${BASH_SOURCE[0]}} at line ${BASH_LINENO[0]:-unknown}."' ERR

##############################################################################
# Default toolchain versions
##############################################################################

GCC_VERSION="13.3.0"

MPI="openmpi"
MPI_VERSION="5.0.3"


##############################################################################
# Default library versions
##############################################################################

OPENBLAS_VERSION="0.3.30"
SCALAPACK_VERSION="2.2.0"
FFTW_VERSION="3.3.10"
LIBXC_VERSION="7.0.0"
HDF5_VERSION="1.14.6"


##############################################################################
# GPU configuration
##############################################################################

GPU=false

GPU_BACKEND="cuda"

# NVIDIA compute capability
#
# V100  -> 70
# A100  -> 80
# H100  -> 90

CUDA_VERSION="12.9"
CUDA_PATCH="12.9.0"

CUDA_ARCHITECTURES="70"

CUDA_HOME="$PREFIX/cuda/$CUDA_VERSION"

CUDA_RUNFILE="cuda_12.9.0_575.51.03_linux.run"

CUDA_URL="https://developer.download.nvidia.com/compute/cuda/$CUDA_PATCH/local_installers/$CUDA_RUNFILE"


##############################################################################
# NVIDIA HPC SDK
##############################################################################

NVHPC_VERSION="26.5"
NVHPC_BUILD="2026_265"

HPCX_VERSION="2.50"

NVHPC_ROOT="$PREFIX/nvhpc"

NVHPC_INSTALLER="nvhpc_${NVHPC_BUILD}_Linux_x86_64_cuda_multi.tar.gz"

NVHPC_URL="https://developer.download.nvidia.com/hpc-sdk/${NVHPC_VERSION}/${NVHPC_INSTALLER}"


##############################################################################
# Installer options
##############################################################################

MODULE_ONLY=false
FORCE=false


##############################################################################
# Build environment variables
#
# These are refreshed after the requested toolchain is loaded.
##############################################################################

CC=""
CXX=""
FC=""

MPICC=""
MPICXX=""
MPIFC=""


##############################################################################
# Download and extraction helpers
##############################################################################

download() {

    ##########################################################################
    # download URL FILE
    #
    # Downloads FILE into the common downloads directory.
    # Does nothing if the file already exists.
    ##########################################################################

    local url="$1"
    local file="$2"

    if [[ ! -f "$DOWNLOAD/$file" ]]; then

        wget -O "$DOWNLOAD/$file" "$url"

    else

        echo "$file already downloaded."

    fi
}


extract() {

    ##########################################################################
    # extract ARCHIVE DIRECTORY
    #
    # Removes any existing source directory and extracts ARCHIVE into SRC.
    ##########################################################################

    local archive="$1"
    local dirname="$2"

    cd "$SRC"

    rm -rf "$dirname"

    tar xf "$DOWNLOAD/$archive"
}


##############################################################################
# Filesystem helpers
##############################################################################

installed() {

    local file="$1"

    [[ -e "$file" ]]
}


already_installed() {

    local path="$1"

    installed "$INSTALL/$path" && ! $FORCE
}


directory_exists() {

    [[ -d "$1" ]]
}


install_dir() {

    ##########################################################################
    # install_dir PACKAGE VERSION
    #
    # Returns the installation directory appropriate for the currently
    # selected compiler/toolchain.
    ##########################################################################

    local package="$1"
    local version="$2"

    local base="$PREFIX"

    if [[ -n "$PREFIX_OVERRIDE" ]]; then
        base="$PREFIX_OVERRIDE"
    fi

    if [[ "$package" == "$COMPILER" ]]; then

        echo "$base/$COMPILER/$version"

    else

        echo "$base/$COMPILER/$COMPILER_VERSION/$package/$version"

    fi
}


##############################################################################
# Library helpers
##############################################################################

library_exists() {

    local lib="$1"

    installed "$INSTALL/lib/$lib" ||
    installed "$INSTALL/lib64/$lib"
}


find_library() {

    local lib="$1"

    if [[ -f "$INSTALL/lib/$lib" ]]; then

        echo "$INSTALL/lib/$lib"
        return 0

    fi

    if [[ -f "$INSTALL/lib64/$lib" ]]; then

        echo "$INSTALL/lib64/$lib"
        return 0

    fi

    return 1
}


find_package_library() {

    ##########################################################################
    # find_package_library ROOT LIBRARY
    ##########################################################################

    local root="$1"
    local lib="$2"

    if [[ -f "$root/lib/$lib" ]]; then

        echo "$root/lib/$lib"
        return 0

    fi

    if [[ -f "$root/lib64/$lib" ]]; then

        echo "$root/lib64/$lib"
        return 0

    fi

    return 1
}


##############################################################################
# Package location helpers
##############################################################################

find_package_include() {

    local root="$1"

    if [[ -d "$root/include" ]]; then

        echo "$root/include"
        return 0

    fi

    return 1
}


find_package_libdir() {

    local root="$1"

    if [[ -d "$root/lib64" ]]; then

        echo "$root/lib64"
        return 0

    fi

    if [[ -d "$root/lib" ]]; then

        echo "$root/lib"
        return 0

    fi

    return 1
}


find_package_cmake() {

    local root="$1"

    if [[ -d "$root/lib64/cmake" ]]; then

        echo "$root/lib64/cmake"
        return 0

    fi

    if [[ -d "$root/lib/cmake" ]]; then

        echo "$root/lib/cmake"
        return 0

    fi

    return 1
}


find_package_pkgconfig() {

    local root="$1"

    if [[ -d "$root/lib64/pkgconfig" ]]; then

        echo "$root/lib64/pkgconfig"
        return 0

    fi

    if [[ -d "$root/lib/pkgconfig" ]]; then

        echo "$root/lib/pkgconfig"
        return 0

    fi

    return 1
}


##############################################################################
# Build environment helpers
##############################################################################

require() {

    command -v "$1" >/dev/null 2>&1 || {

        echo "Error: '$1' not found."
        exit 1

    }
}


require_gpu() {

    require nvidia-smi

    if [[ ! -x "$CUDA_HOME/bin/nvcc" ]]; then

        echo
        echo "ERROR: CUDA Toolkit not installed."
        echo
        echo "Run:"
        echo "    ./09-cuda.sh"
        echo

        exit 1

    fi
}


##############################################################################
# Toolchain selection
##############################################################################

set_COMPILER_nvhpc_gcc(){
    local gpu_flag="$1"

    if $gpu_flag; then
        COMPILER="nvhpc"

    else
        COMPILER="gcc"
    fi
}

select_toolchain() {

    ##########################################################################
    # Check if GPU builds are requested. If so, use the NVIDIA HPC SDK toolchain.
    # If not, use the GCC toolchain.
    #   GPU builds use NVHPC. 
    #   CPU builds use GCC.
    #
    # This function sets the following variables:
    #   COMPILER                (gcc or nvhpc)
    #   COMPILER_VERSION        (version of the selected compiler)
    #   MPI                     (openmpi or hpcx)
    #   MPI_VERSION             (version of the selected MPI)
    #   TOOLCHAIN               (installation prefix for the selected compiler)
    #   MPI_ROOT                (installation prefix for the selected MPI)
    #   OPENBLAS_ROOT           (installation prefix for OpenBLAS)
    #   FFTW_ROOT               (installation prefix for FFTW)
    #   LIBXC_ROOT              (installation prefix for Libxc)
    #   HDF5_ROOT               (installation prefix for HDF5)
    #   SCALAPACK_ROOT          (installation prefix for ScaLAPACK)
    ##########################################################################

    if $GPU; then

        COMPILER="nvhpc"

    else

        COMPILER="gcc"

    fi


    case "$COMPILER" in

        gcc)

            COMPILER_VERSION="$GCC_VERSION"

            # Default MPI remains OpenMPI.
            MPI="openmpi"

            ;;


        nvhpc)

            COMPILER_VERSION="$NVHPC_VERSION"

            MPI="hpcx"
            MPI_VERSION="$HPCX_VERSION"

            ;;

        *)

            echo
            echo "ERROR: Unknown compiler toolchain: $COMPILER"
            echo

            exit 1

            ;;

    esac


    TOOLCHAIN="$PREFIX/$COMPILER/$COMPILER_VERSION"

    MPI_ROOT="$TOOLCHAIN/$MPI/$MPI_VERSION"

    OPENBLAS_ROOT="$TOOLCHAIN/openblas/$OPENBLAS_VERSION"
    FFTW_ROOT="$TOOLCHAIN/fftw/$FFTW_VERSION"
    LIBXC_ROOT="$TOOLCHAIN/libxc/$LIBXC_VERSION"
    HDF5_ROOT="$TOOLCHAIN/hdf5/$HDF5_VERSION"
    SCALAPACK_ROOT="$TOOLCHAIN/scalapack/$SCALAPACK_VERSION"
}


##############################################################################
# Load toolchain
##############################################################################

load_toolchain() {

    ##########################################################################
    # load_toolchain [MPI_VERSION]
    #
    # Without an argument:
    #
    #     Load the default MPI version from config.sh.
    #
    # With an argument:
    #
    #     Load the explicitly requested MPI version.
    #
    # Example:
    #
    #     load_toolchain
    #     load_toolchain 4.1.8
    #
    # Purpose:  This function loads the selected compiler and MPI toolchain into the environment.
    #           Uses the module system to load the appropriate compiler and MPI modules.
    #
    # If MPI_VERSION is provided, it will load that specific version of MPI. 
    # Otherwise, it will load the default version specified in config.sh.
    #
    # If COMPILER is set to "nvhpc", it will load the NVIDIA HPC SDK and HPC-X modules.
    # If COMPILER is set to "gcc", 
    #       It will load the GCC and OpenMPI modules.
    #       If GPU is true, it will also load the CUDA module.
    #
    # After loading the modules, it sets the following environment variables:
    #   CC, CXX, FC:  Compiler executables
    #   MPICC, MPICXX, MPIFC:  MPI compiler wrappers
    #   MPIRUN:  MPI run command
    ##########################################################################

    local requested_mpi="${1:-$MPI_VERSION}"


    module purge

    module use "$MODULES/Core"


    case "$COMPILER" in

        gcc)

            module load "gcc/$COMPILER_VERSION"

            if $GPU; then

                module load "cuda/$CUDA_VERSION"

            fi

            module load "$MPI/$requested_mpi"

            MPI_VERSION="$requested_mpi"

            CC=$(command -v gcc)
            CXX=$(command -v g++)
            FC=$(command -v gfortran)

            ;;


        nvhpc)

            module load "nvhpc/$COMPILER_VERSION"
            module load "hpcx/$HPCX_VERSION"

            MPI="hpcx"
            MPI_VERSION="$HPCX_VERSION"

            CC=$(command -v nvc)
            CXX=$(command -v nvc++)
            FC=$(command -v nvfortran)

            ;;


        *)

            echo
            echo "ERROR: Unknown compiler toolchain: $COMPILER"
            echo

            exit 1

            ;;

    esac

    MPICC=$(command -v mpicc)
    MPICXX=$(command -v mpicxx)
    MPIFC=$(command -v mpifort)
    MPIRUN=$(command -v mpirun)

    export CC CXX FC
    export MPICC MPICXX MPIFC MPIRUN

}


##############################################################################
# Dependency loading
##############################################################################

load_dependency() {

    ##########################################################################
    # load_dependency PACKAGE [VERSION]
    #
    # Loads one dependency.
    #
    # If VERSION is omitted, the default version from config.sh is used.
    #
    # Examples:
    #
    #     load_dependency openblas
    #     load_dependency openblas 0.3.30
    #     load_dependency openmpi 4.1.8
    #
    ##########################################################################

    local package="$1"
    local version="${2:-}"


    case "$package" in

        openmpi)

            [[ -n "$version" ]] || version="$MPI_VERSION"

            module load "openmpi/$version"

            MPI="openmpi"
            MPI_VERSION="$version"

            MPI_ROOT="$TOOLCHAIN/$MPI/$MPI_VERSION"

            ;;


        openblas)

            [[ -n "$version" ]] || version="$OPENBLAS_VERSION"

            module load "openblas/$version"

            OPENBLAS_VERSION="$version"
            OPENBLAS_ROOT="$TOOLCHAIN/openblas/$OPENBLAS_VERSION"

            ;;


        fftw)

            [[ -n "$version" ]] || version="$FFTW_VERSION"

            module load "fftw/$version"

            FFTW_VERSION="$version"
            FFTW_ROOT="$TOOLCHAIN/fftw/$FFTW_VERSION"

            ;;


        scalapack)

            [[ -n "$version" ]] || version="$SCALAPACK_VERSION"

            module load "scalapack/$version"

            SCALAPACK_VERSION="$version"
            SCALAPACK_ROOT="$TOOLCHAIN/scalapack/$SCALAPACK_VERSION"

            ;;


        libxc)

            [[ -n "$version" ]] || version="$LIBXC_VERSION"

            module load "libxc/$version"

            LIBXC_VERSION="$version"
            LIBXC_ROOT="$TOOLCHAIN/libxc/$LIBXC_VERSION"

            ;;


        hdf5)

            [[ -n "$version" ]] || version="$HDF5_VERSION"

            module load "hdf5/$version"

            HDF5_VERSION="$version"
            HDF5_ROOT="$TOOLCHAIN/hdf5/$HDF5_VERSION"

            ;;


        *)

            echo
            echo "ERROR: Unknown dependency: $package"
            echo

            exit 1

            ;;

    esac
}


##############################################################################
# Multiple dependency loader
##############################################################################

load_dependencies() {

    for package in "$@"; do

        load_dependency "$package"

    done
}


##############################################################################
# Parse installer command-line options
##############################################################################

parse_build_args() {

    MODULE_ONLY=false
    FORCE=false

    GPU=false
    LITE=false

    BUILD_TYPE="Release"

    JOBS="${JOBS:-$(nproc)}"

    PREFIX_OVERRIDE=""
    VERSION_OVERRIDE=""


    while [[ $# -gt 0 ]]; do

        case "$1" in

            --module-only)
                MODULE_ONLY=true
                ;;

            --force)
                FORCE=true
                ;;


            --gpu)
                GPU=true
                ;;


            --cpu)
                GPU=false
                ;;

            --lite)
                LITE=true
                ;;
            --debug)
                BUILD_TYPE="Debug"
                ;;

            --release)
                BUILD_TYPE="Release"
                ;;


            --jobs)
                shift

                if [[ $# -eq 0 ]]; then

                    echo "Error: --jobs requires an argument."
                    exit 1

                fi

                JOBS="$1"

                ;;


            --prefix)
                shift

                if [[ $# -eq 0 ]]; then

                    echo "Error: --prefix requires an argument."
                    exit 1

                fi

                PREFIX_OVERRIDE="$1"

                ;;


            --version)

                shift

                if [[ $# -eq 0 ]]; then

                    echo "Error: --version requires an argument."
                    exit 1

                fi

                VERSION_OVERRIDE="$1"

                ;;


            --help|-h)

                cat <<EOF

Usage:

    $0 [OPTIONS]


General options

    --module-only
        Regenerate only the module file.

    --force
        Rebuild even if already installed.


Build configuration

    --cpu
        Build the CPU version (default).
    --gpu
        Build the GPU/CUDA version.
    --lite
        Build the lightweight variant.
    --debug
        Build a Debug version.
    --release
        Build a Release version.


Performance

    --jobs N
        Use N compilation jobs.
        Default: $(nproc)


Installation

    --prefix DIR
        Override installation prefix.


Version

    --version VERSION
        Override the default software version.

EOF

                exit 0

                ;;


            *)

                echo "Unknown option: $1"
                echo
                echo "Run '$0 --help' for usage."

                exit 1

                ;;

        esac

        shift

    done
}


##############################################################################
# Resolve module name, including an optional build variant
#
# Usage:
#     MODULE_VARIANT=cpu
#     resolve_module_name qe
#
# Returns:
#     qe-cpu
#
##############################################################################

resolve_module_name() {

    local name="$1"
    local variant="${MODULE_VARIANT:-}"

    if [[ -n "$variant" ]]; then
        printf '%s-%s' "$name" "$variant"
    else
        printf '%s' "$name"
    fi
}

##############################################################################
# Write an Lmod module file
#
# write_module LEVEL NAME VERSION ROOT [EXTRA] [DEPENDENCIES...]
# 
# Args:
#   LEVEL:      core (Compiler, CUDA, etc.), 
#               compiler (Libraries built with a compiler.), 
#               mpi (Applications/libraries built with a compiler + MPI.)
#   Name:       Name you want to give module
#   Version:    Version of code to install
#   Root:       Path where installed
#   Extras:     Dependencies   
#
#   Optional build-variant settings:
#
#     MODULE_VARIANT=cpu
#     MODULE_VARIANT=gpu
#
#     MODULE_FAMILY=qe
#
#   When MODULE_VARIANT is specified:
#     qe + cpu -> qe-cpu
#     qe + gpu -> qe-gpu
#
# Usage:
##############################################################################

write_module() {

    local level="$1"
    local name="$2"
    local version="$3"
    local root="$4"

    shift 4

    # Resolve the logical module name.
    local module_name
    module_name="$(resolve_module_name "$name")"

    local variant="${MODULE_VARIANT:-}"
    local family_name="${MODULE_FAMILY:-}"

    # Validate variant.
    if [[ -n "$variant" ]]; then

        if [[ ! "$variant" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ ]]; then
            echo "ERROR: Invalid MODULE_VARIANT: $variant" >&2
            return 1
        fi

        # CPU/GPU variants of the same package belong to one family.
        family_name="${family_name:-$name}"

    fi

    # Validate Lmod family name.
    if [[ -n "$family_name" ]]; then

        if [[ ! "$family_name" =~ ^[a-zA-Z][a-zA-Z0-9_]*$ ]]; then
            echo "ERROR: Invalid MODULE_FAMILY: $family_name" >&2
            return 1
        fi

    fi

    # --------------------------------------------------------
    # EXTRA AND DEPENDENCIES
    # --------------------------------------------------------

    local extra=""

    if [[ $# -gt 0 ]]; then
        extra="$1"
        shift
    fi

    local dependencies=("$@")

    # --------------------------------------------------------
    # PATH MODE
    # --------------------------------------------------------

    local path_mode="bin"
    local path_code=""

    if (( ${#dependencies[@]} > 0 )); then

        local last_dependency="${dependencies[-1]}"

        if [[ "$last_dependency" == "root_path" ]]; then
            path_mode="root"
            unset 'dependencies[-1]'
        fi

    fi

    # local dependencies=("$@")

    #All module files should prepend the root/bin directory to PATH. 
    #But if the module file is for a package that has a root_path, then prepend the root path instead of root/bin. 
    #This is useful for packages like Orca that have executables in the root path.
    #--Select if "bin" or "root" path mode is used based on the last argument in dependencies 
    #--and strip it from the dependencies array if it is "root_path".
    # local path_mode="bin"
    # local path_code=""

    # if [[ "${dependencies[-1]:-}" == "root_path" ]]; then
    #     path_mode="root"
    #     unset 'dependencies[-1]'
    # fi

    #--Set path_code based on the path_mode
    if [[ "$path_mode" == "root" ]]; then
        path_code='prepend_path("PATH", root)'
    else
        path_code='prepend_path("PATH", pathJoin(root, "bin"))'
    fi

    # --------------------------------------------------------
    # DEPENDENCY CODE
    # --------------------------------------------------------

    local dependency_code=""

    for dep in "${dependencies[@]}"; do
        dependency_code+="depends_on(\"$dep\")"$'\n'
    done

    # --------------------------------------------------------
    # FAMILY CODE
    # --------------------------------------------------------

    local family_code=""

    if [[ -n "$family_name" ]]; then
        family_code="family(\"$family_name\")"
    fi

    # --------------------------------------------------------
    # MODULE HIERARCHY
    # --------------------------------------------------------

    local module_dir
    local hierarchy=""

    case "$level" in

        core)

            module_dir="$MODULES/Core/$module_name"

            hierarchy=$(cat <<EOF
prepend_path("MODULEPATH",
             pathJoin("$MODULES",
                      "Compiler",
                      "$COMPILER",
                      "$COMPILER_VERSION"))
EOF
)

            ;;


        compiler)

            module_dir="$MODULES/Compiler/$COMPILER/$COMPILER_VERSION/$module_name"

            if [[ "$extra" == *'family("mpi")'* ]]; then

                hierarchy=$(cat <<EOF
prepend_path("MODULEPATH",
             pathJoin("$MODULES",
                      "MPI",
                      "$COMPILER",
                      "$COMPILER_VERSION",
                      "$MPI",
                      "$version"))
EOF
)

            fi

            ;;


        mpi)

            module_dir="$MODULES/MPI/$COMPILER/$COMPILER_VERSION/$MPI/$MPI_VERSION/$module_name"

            ;;


        *)

            echo "Unknown module level: $level" >&2
            return 1

            ;;

    esac

    # --------------------------------------------------------
    # WRITE MODULEFILE
    # --------------------------------------------------------

    mkdir -p "$module_dir"

    cat > "$module_dir/$version.lua" <<EOF

help([[
$name $version ${variant:+($variant build)}
]])

whatis("Name: $name")
whatis("Version: $version")
$(if [[ -n "$variant" ]]; then echo "whatis(\"Build: $variant\")"; fi)

local root="$root"

$hierarchy

$family_code

$dependency_code

$extra

$path_code

if isDir(pathJoin(root, "lib")) then
    prepend_path("LD_LIBRARY_PATH", pathJoin(root, "lib"))
    prepend_path("LIBRARY_PATH", pathJoin(root, "lib"))
    prepend_path("PKG_CONFIG_PATH", pathJoin(root, "lib", "pkgconfig"))
end

if isDir(pathJoin(root, "lib64")) then
    prepend_path("LD_LIBRARY_PATH", pathJoin(root, "lib64"))
    prepend_path("LIBRARY_PATH", pathJoin(root, "lib64"))
    prepend_path("PKG_CONFIG_PATH", pathJoin(root, "lib64", "pkgconfig"))
end

if isDir(pathJoin(root, "include")) then
    prepend_path("CPATH", pathJoin(root, "include"))
end

if isDir(pathJoin(root, "share", "man")) then
    prepend_path("MANPATH", pathJoin(root, "share", "man"))
end

EOF

    echo "Module written: $module_name/$version"
    echo "Modulefile: $module_dir/$version.lua"
}


##############################################################################
# GPU validation
##############################################################################

validate_gpu_configuration() {

    if ! $GPU; then

        return 0

    fi


    if [[ "$GPU_BACKEND" != "cuda" ]]; then

        echo
        echo "ERROR: Unsupported GPU backend: $GPU_BACKEND"
        echo

        exit 1

    fi


    if [[ ! -d "$CUDA_HOME" ]]; then

        echo
        echo "ERROR: CUDA_HOME does not exist:"
        echo
        echo "    $CUDA_HOME"
        echo

        exit 1

    fi


    if [[ ! -x "$CUDA_HOME/bin/nvcc" ]]; then

        echo
        echo "ERROR: nvcc not found."
        echo
        echo "Expected:"
        echo
        echo "    $CUDA_HOME/bin/nvcc"
        echo

        exit 1

    fi


    if [[ ! "$CUDA_ARCHITECTURES" =~ ^[0-9]+$ ]]; then

        echo
        echo "ERROR: Invalid CUDA_ARCHITECTURES:"
        echo
        echo "    $CUDA_ARCHITECTURES"
        echo

        exit 1

    fi
}





summary() {
    # Prints a summary of the build configuration and installation details.
    # Usage:
    #  summary NAME EXECUTABLES...
    # Example: 
    #    EXECUTABLES=( "pw.x" "ph.x")
    #    summary "Quantum Espresso" "${EXECUTABLES[@]}"

    local NAME="$1"
    shift
    local EXECUTABLES=("$@")

    echo
    echo "============================================================="
    echo " $NAME $VERSION"
    echo "============================================================="
    echo

    if $GPU; then
        echo "Build:"
        echo "    GPU / CUDA"
    else
        echo "Build:"
        echo "    CPU"
    fi

    echo
    echo "Compiler:"
    echo "    $COMPILER/$COMPILER_VERSION"

    echo
    echo "MPI:"
    echo "    $MPI/$MPI_VERSION"

    echo
    echo "Installation:"
    echo "    $INSTALL"

    echo
    echo "Module:"
    local module_base_name="${MODULE_BASE_NAME:-$NAME}"
    local module_name
    module_name="$(resolve_module_name "$module_base_name")"

    echo "    $MODULES/MPI/$COMPILER/$COMPILER_VERSION/$MPI/$MPI_VERSION/$module_name/$VERSION.lua"
    
    echo
    echo "Executable:"
    # echo "    lmp"
    for exe in "${EXECUTABLES[@]}"; do
        echo "    $exe"
    done

    echo "Done."
}

# ##############################################################################
# # load_module_chain
# #
# # Load a hierarchical Lmod module and its prerequisites.
# #
# # Usage:
# #
# #     load_module_chain <module>/<version>
# #
# # Example:
# #
# #     load_module_chain orca/6.1.1
# #
# # The function queries `module spider` to determine the prerequisite chain
# # required to make the requested module available. It then loads the
# # prerequisite modules in order, followed by the requested module.
# #
# # This avoids hard-coding compiler, MPI, or other dependency versions in
# # job-submission scripts. Dependency information is instead obtained from
# # the Lmod module hierarchy.
# #
# # For example, if:
# #     module spider orca/6.1.1
# #
# # reports:
# #     gcc/13.3.0  openmpi/4.1.8
# #
# # then:
# #     load_module_chain orca/6.1.1
# #
# # is equivalent to:
# #
# #     module load gcc/13.3.0
# #     module load openmpi/4.1.8
# #     module load orca/6.1.1
# #
# # If `module spider` cannot determine a prerequisite chain, the function
# # prints the spider output and returns a non-zero status.
# #
# # Currently, when multiple prerequisite chains are reported, the first
# # available chain is selected.
# #
# ##############################################################################
# load_module_chain() {

#     local target="$1"

#     if [[ -z "$target" ]]; then
#         echo "load_module_chain: missing module name" >&2
#         return 1
#     fi

#     local spider_output
#     spider_output="$(module spider "$target" 2>&1)" || {
#         echo "$spider_output" >&2
#         return 1
#     }

#     local chain

#     chain="$(
#         awk '
#             /You will need to load all module\(s\) on any one of the lines below/ {
#                 in_requirements=1
#                 next
#             }

#             in_requirements && /^[[:space:]]+Help:/ {
#                 exit
#             }

#             in_requirements &&
#             /^[[:space:]]+[A-Za-z0-9_.+-]+\/[A-Za-z0-9_.+-]+([[:space:]]+[A-Za-z0-9_.+-]+\/[A-Za-z0-9_.+-]+)*[[:space:]]*$/ {
#                 sub(/^[[:space:]]+/, "")
#                 print
#                 exit
#             }
#         ' <<< "$spider_output"
#     )"

#     if [[ -z "$chain" ]]; then
#         echo "load_module_chain: could not determine prerequisites for $target" >&2
#         echo "$spider_output" >&2
#         return 1
#     fi

#     echo "Loading module chain: $chain" >&2

#     local module
#     read -ra modules <<< "$chain"

#     for module in "${modules[@]}"; do
#         module load "$module"
#     done

#     module load "$target"
# }