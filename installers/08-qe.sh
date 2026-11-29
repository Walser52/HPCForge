#!/usr/bin/env bash

set -Eeuo pipefail

##############################################################################
# Quantum ESPRESSO installer
#
# Examples:
#   ./08-qe.sh                    # Default CPU build
#   ./08-qe.sh --gpu              # GPU build
#   ./08-qe.sh --version 7.5      # QE 7.5 CPU build
#   ./08-qe.sh --version 7.5 --gpu
#   ./08-qe.sh --module-only      # Generate module for an existing build
#   ./08-qe.sh --force            # Rebuild the selected variant
##############################################################################

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../config.sh"

# Parse the common HPCForge installer options (GPU/CPU, version, jobs, etc.).
parse_build_args "$@"

##############################################################################
# Configuration
##############################################################################

configure_package() {
    NAME="qe"
    QE_DEFAULT_VERSION="7.4"
    VERSION="${VERSION_OVERRIDE:-$QE_DEFAULT_VERSION}"

    if $LITE; then
        MODULE_VERSION="${VERSION}-lite"
    else
        MODULE_VERSION="$VERSION"
    fi

    # MODULE_VARIANT and COMPILER are selected before the toolchain is loaded.
    # CPU and GPU builds are mutually exclusive at the module level.
    MODULE_FAMILY="qe"

    BASE_INSTALL="$(install_dir "$NAME" "$MODULE_VERSION")"
    INSTALL="$BASE_INSTALL/$COMPILER/$COMPILER_VERSION/$MPI/$MPI_VERSION"
    BUILD_DIR="$BUILD/qe-${MODULE_VERSION}-${COMPILER}-${COMPILER_VERSION}-${MPI}-${MPI_VERSION}"

    ARCHIVE="qe-${VERSION}-ReleasePack.tar.gz"
    URL="https://gitlab.com/QEF/q-e/-/archive/qe-${VERSION}/${ARCHIVE}"

    EXECUTABLES=(
        pw.x
        ph.x
        bands.x
        dos.x
        projwfc.x
        pp.x
    )
}

##############################################################################
# Toolchain and dependencies
##############################################################################

load_qe_toolchain() {
    if $GPU; then
        MODULE_VARIANT="gpu"
        COMPILER="nvhpc"
    else
        MODULE_VARIANT="cpu"
        COMPILER="gcc"
    fi

    select_toolchain
    load_toolchain

    load_dependencies openblas fftw scalapack libxc

    if ! $LITE; then
        load_dependencies hdf5
    fi

    if $GPU; then
        validate_gpu_configuration
    fi
}

check_library() {
    local root="$1"
    shift

    local candidate
    for candidate in "$@"; do
        if find_package_library "$root" "$candidate" >/dev/null 2>&1; then
            return 0
        fi
    done

    printf 'ERROR: None of the expected libraries were found under %s: %s\n' \
        "$root" "$*" >&2
    return 1
}

check_prerequisites() {
    require "$MPICC"
    require "$MPIFC"
    require cmake
    require make
    require pkg-config

    echo "Checking QE dependencies..."

    check_library "$OPENBLAS_ROOT" libopenblas.so
    check_library "$SCALAPACK_ROOT" libscalapack.so
    check_library "$FFTW_ROOT" libfftw3.so
    check_library "$LIBXC_ROOT" libxc.so libxc.a
    check_library "$LIBXC_ROOT" libxcf03.so libxcf03.a

    if ! $LITE; then
        check_library "$HDF5_ROOT" libhdf5.so
    fi
}

##############################################################################
# Reporting
##############################################################################

print_build_configuration() {
    local module_name="${NAME}-${MODULE_VARIANT}"

    echo
    echo "============================================================="
    echo " Quantum ESPRESSO ${VERSION}"
    echo "============================================================="
    echo
    echo "Build configuration:"

    if $GPU; then
        echo "    Accelerator : GPU / CUDA"
    else
        echo "    Accelerator : CPU"
    fi

    echo "    Compiler    : ${COMPILER}/${COMPILER_VERSION}"
    echo "    MPI         : ${MPI}/${MPI_VERSION}"
    echo "    Build type  : ${BUILD_TYPE}"
    echo "    Jobs        : ${JOBS}"
    echo "    Lite build  : ${LITE}"
    echo
    echo "Installation:"
    echo "    ${INSTALL}"
    echo
    echo "Module:"
    echo "    ${MODULES}/MPI/${COMPILER}/${COMPILER_VERSION}/${MPI}/${MPI_VERSION}/${module_name}/${MODULE_VERSION}.lua"
    echo
    echo "Module-only:"
    echo "    ${MODULE_ONLY}"
    echo
}

print_installation_summary() {
    local module_name="${NAME}-${MODULE_VARIANT}"

    echo
    echo "============================================================="
    echo " Quantum ESPRESSO ${VERSION}"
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
    echo "    ${COMPILER}/${COMPILER_VERSION}"

    echo
    echo "MPI:"
    echo "    ${MPI}/${MPI_VERSION}"

    echo
    echo "Installation:"
    echo "    ${INSTALL}"

    echo
    echo "Module:"
    echo "    ${MODULES}/MPI/${COMPILER}/${COMPILER_VERSION}/${MPI}/${MPI_VERSION}/${module_name}/${MODULE_VERSION}.lua"

    echo
    echo "Executables:"
    local executable
    for executable in "${EXECUTABLES[@]}"; do
        printf '    %s\n' "$executable"
    done

    echo
    echo "Done."
}

##############################################################################
# Source preparation
##############################################################################

prepare_source() {
    local source_dir=""

    # Reuse an already extracted source tree when available.
    source_dir="$(find "$SRC" -maxdepth 1 -type d \
        -name "q-e-qe-${VERSION}*" -print -quit 2>/dev/null || true)"

    if [[ -n "$source_dir" ]]; then
        if [[ ! -f "$source_dir/CMakeLists.txt" ]]; then
            echo "ERROR: Existing QE source directory is incomplete:" >&2
            echo "    $source_dir" >&2
            return 1
        fi

        echo "Using existing source directory:"
        echo "    $source_dir"
        QE_SRC="$source_dir"
        return 0
    fi

    echo
    echo "Downloading Quantum ESPRESSO..."
    echo "    $URL"
    download "$URL" "$ARCHIVE"

    echo
    echo "Extracting source..."
    extract "$ARCHIVE" "q-e-qe-${VERSION}"

    QE_SRC="$(find "$SRC" -maxdepth 1 -type d \
        -name "q-e-qe-${VERSION}*" -print -quit)"

    if [[ -z "$QE_SRC" ]]; then
        echo "ERROR: Could not locate the extracted QE source directory." >&2
        return 1
    fi

    echo "Using source directory:"
    echo "    $QE_SRC"
}

##############################################################################
# CMake configuration and build
##############################################################################

configure_qe_build() {
    CMAKE_ARGS=(
        "-DCMAKE_INSTALL_PREFIX=${INSTALL}"
        "-DCMAKE_BUILD_TYPE=${BUILD_TYPE}"
        "-DCMAKE_C_COMPILER=${MPICC}"
        "-DCMAKE_Fortran_COMPILER=${MPIFC}"
        "-DCMAKE_PREFIX_PATH=${OPENBLAS_ROOT};${FFTW_ROOT};${SCALAPACK_ROOT}"
        "-DLIBXC_ROOT=${LIBXC_ROOT}"
        -DQE_ENABLE_MPI=ON
        -DQE_ENABLE_OPENMP=ON
        -DQE_ENABLE_SCALAPACK=ON
        -DQE_ENABLE_LIBXC=ON
    )

    if $LITE; then
        CMAKE_ARGS+=( -DQE_ENABLE_HDF5=OFF )
    else
        CMAKE_ARGS+=(
            "-DHDF5_ROOT=${HDF5_ROOT}"
            -DQE_ENABLE_HDF5=ON
        )
    fi

    if $GPU; then
        echo
        echo "Configuring CUDA support..."

        CMAKE_ARGS+=(
            -DQE_ENABLE_CUDA=ON
            "-DCMAKE_CUDA_ARCHITECTURES=${CUDA_ARCHITECTURES}"
            "-DCMAKE_CUDA_COMPILER=${CUDA_HOME}/bin/nvcc"
        )
    fi

    echo
    echo "PKG_CONFIG_PATH=${PKG_CONFIG_PATH:-}"
    pkg-config --modversion libxc
    pkg-config --libs libxc
    pkg-config --cflags libxc

    echo
    echo "Running CMake..."
    cmake "${CMAKE_ARGS[@]}" "$QE_SRC"
}

build_and_install_qe() {
    echo
    echo "Preparing build directory..."
    rm -rf -- "$BUILD_DIR"
    mkdir -p "$BUILD_DIR"
    cd "$BUILD_DIR"

    configure_qe_build

    echo
    echo "Building Quantum ESPRESSO..."
    cmake --build . --parallel "$JOBS"

    echo
    echo "Installing Quantum ESPRESSO..."
    cmake --install .
}

##############################################################################
# Build decision
##############################################################################

install_qe() {
    if $MODULE_ONLY; then
        echo "Module-only requested; skipping build and installation."
        return 0
    fi

    if installed "$INSTALL/bin/pw.x"; then
        if ! $FORCE; then
            echo "Quantum ESPRESSO ${VERSION} (${MODULE_VARIANT}) is already installed."
            echo "Use --force to rebuild."
            return 0
        fi
    fi

    if $FORCE; then
        echo "Force enabled; removing selected installation:"
        echo "    $INSTALL"

        # Guard against an empty or root-level path before recursive removal.
        if [[ -z "$INSTALL" || "$INSTALL" == "/" ]]; then
            echo "ERROR: Refusing to remove unsafe installation path." >&2
            return 1
        fi

        rm -rf -- "$INSTALL"
    fi

    prepare_source

    echo
    echo "Building QE ${VERSION} (${MODULE_VARIANT})..."
    build_and_install_qe
}

##############################################################################
# Module generation
##############################################################################

generate_module() {
    local module_dependencies=(
        "openblas/${OPENBLAS_VERSION}"
        "fftw/${FFTW_VERSION}"
        "libxc/${LIBXC_VERSION}"
        "scalapack/${SCALAPACK_VERSION}"
    )

    if ! $LITE; then
        module_dependencies+=( "hdf5/${HDF5_VERSION}" )
    fi

    echo
    echo "Generating module ${NAME}-${MODULE_VARIANT}/${MODULE_VERSION}..."

    # write_module expects the compiler and MPI hierarchy modules as
    # dependencies, followed by the package-library dependencies.
    write_module \
        mpi \
        "$NAME" \
        "$MODULE_VERSION" \
        "$INSTALL" \
        "" \
        "$COMPILER/$COMPILER_VERSION" \
        "$MPI/$MPI_VERSION" \
        "${module_dependencies[@]}"
}

##############################################################################
# Validation
##############################################################################

verify_installation() {
    if ! installed "$INSTALL/bin/pw.x"; then
        echo "ERROR: Quantum ESPRESSO installation is incomplete." >&2
        echo "Expected executable: $INSTALL/bin/pw.x" >&2
        return 1
    fi

    echo "Verified executable: $INSTALL/bin/pw.x"
}

##############################################################################
# Main
##############################################################################

main() {
    load_qe_toolchain
    configure_package
    check_prerequisites
    print_build_configuration

    install_qe
    verify_installation
    generate_module
    print_installation_summary
}

main "$@"