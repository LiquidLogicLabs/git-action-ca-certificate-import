#!/bin/bash
set -eo pipefail

# Color codes for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Helper functions
log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

log_debug() {
    if [ "$INPUT_VERBOSE" = "true" ]; then
        echo -e "${CYAN}[DEBUG]${NC} $1"
    fi
}

run_privileged() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
        return $?
    fi

    if command -v sudo >/dev/null 2>&1; then
        sudo "$@"
        return $?
    fi

    log_error "This action requires root privileges (or sudo), but sudo is not available."
    exit 1
}

is_url() {
    [[ "${1,,}" =~ ^https?:// ]]
}

# A URL for the log: userinfo (user:token@) and the query string and fragment (presigned
# signatures, ?token=) are replaced with ***.
redact_url() {
    local u="$1" tail=""
    if [[ "$u" == *[?#]* ]]; then
        u="${u%%[?#]*}"
        tail="?***"
    fi
    if [[ "$u" =~ ^([A-Za-z][A-Za-z0-9+.-]*://)[^/]*@(.*)$ ]]; then
        u="${BASH_REMATCH[1]}***@${BASH_REMATCH[2]}"
    fi
    printf '%s%s' "$u" "$tail"
}

# Register the credential-bearing parts of a URL with the runner's log masker, so they are
# hidden even where the URL is printed unredacted (set -x traces in verbose mode, curl
# errors). Must run before set -x, or the ::add-mask:: lines are themselves traced.
mask_url_secrets() {
    local u="$1" rest authority userinfo query kv parts
    rest="${u#*://}"
    authority="${rest%%[/?#]*}"
    if [[ "$authority" == *@* ]]; then
        userinfo="${authority%@*}"
        echo "::add-mask::$userinfo"
        if [[ "$userinfo" == *:* ]] && [ -n "${userinfo#*:}" ]; then
            echo "::add-mask::${userinfo#*:}"
        fi
    fi
    if [[ "$u" == *\?* ]]; then
        query="${u#*\?}"
        query="${query%%#*}"
        if [ -n "$query" ]; then
            echo "::add-mask::$query"
            IFS='&' read -ra parts <<< "$query"
            for kv in "${parts[@]}"; do
                [[ "$kv" == *=* ]] && [ -n "${kv#*=}" ] && echo "::add-mask::${kv#*=}"
            done
        fi
    fi
    return 0
}

if is_url "$INPUT_CERTIFICATE"; then
    mask_url_secrets "$INPUT_CERTIFICATE"
fi

# Enable verbose mode if requested
if [ "$INPUT_VERBOSE" = "true" ]; then
    set -x
    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BLUE}🔍 VERBOSE MODE ENABLED${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    log_debug "Environment Information:"
    if is_url "$INPUT_CERTIFICATE"; then
        log_debug "  INPUT_CERTIFICATE: $(redact_url "$INPUT_CERTIFICATE")"
    else
        log_debug "  INPUT_CERTIFICATE: ${INPUT_CERTIFICATE:0:50}${INPUT_CERTIFICATE:+...}"
    fi
    log_debug "  INPUT_CERTIFICATE_NAME: ${INPUT_CERTIFICATE_NAME:-<not set>}"
    log_debug "  INPUT_VERBOSE: ${INPUT_VERBOSE}"
    log_debug "  INPUT_GENERATE_BUILDKIT: ${INPUT_GENERATE_BUILDKIT:-<not set>}"
    log_debug "  INPUT_BUILDKIT_REGISTRIES: ${INPUT_BUILDKIT_REGISTRIES:-<not set>}"
    log_debug "  INPUT_SKIP_CERTIFICATE_CHECK: ${INPUT_SKIP_CERTIFICATE_CHECK:-<not set>}"
    log_debug "  Working Directory: $(pwd)"
    log_debug "  User: $(whoami 2>/dev/null || echo '<unknown>')"
    log_debug "  Runner OS: ${RUNNER_OS:-<not set>}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
fi

# Validate required inputs
if [ -z "$INPUT_CERTIFICATE" ]; then
    log_error "certificate input is required"
    exit 1
fi

# Function to detect certificate source type. Always returns 0: the caller branches on the
# echoed type, and a non-zero return inside CERT_TYPE=$(...) would end the script under
# set -e before the explanation for an unrecognised input is printed.
# Matching is done in bash, not by piping the input to grep: under pipefail a large input
# makes `echo | grep -q` fail with SIGPIPE once grep exits on its first match.
detect_certificate_type() {
    local input="$1"

    # 1. Check if it's a URL (highest priority - most specific)
    if [[ "${input,,}" =~ ^https:// ]]; then
        echo "url"
        return 0
    fi
    if [[ "${input,,}" =~ ^http:// ]]; then
        echo "insecure-url"
        return 0
    fi

    # 2. Check if it's inline content (contains PEM markers)
    # This check comes before file existence to handle edge cases where
    # a string contains PEM content but also looks like a file path
    if [[ "$input" == *"-----BEGIN CERTIFICATE-----"* ]] || [[ "$input" =~ BEGIN[[:space:]]+.*CERTIFICATE ]]; then
        echo "inline"
        return 0
    fi

    # 3. Check if it's a file path that exists
    if [ -f "$input" ]; then
        echo "file"
        return 0
    fi

    # 4. Could not determine type
    echo "unknown"
    return 0
}

# Write a step output using a random heredoc delimiter.
#
# `echo "name=$VALUE" >> $GITHUB_OUTPUT` lets a newline in $VALUE start a second assignment
# and set any other output. The delimiter is randomised so a value cannot close the block by
# containing the delimiter itself. $GITHUB_OUTPUT is quoted (SC2086).
write_output() {
    _wo_name="$1"
    _wo_value="$2"
    _wo_delim="EOF_$(head -c 16 /dev/urandom | od -An -tx1 | tr -d ' \n')"
    {
        printf '%s<<%s\n' "$_wo_name" "$_wo_delim"
        printf '%s\n' "$_wo_value"
        printf '%s\n' "$_wo_delim"
    } >> "$GITHUB_OUTPUT"
}

# Check that a PEM file holds certificates and nothing else, and that openssl parses each
# one. The trust store is world-readable and update-ca-certificates concatenates whatever it
# finds into the system bundle without checking it, so a private key or a corrupt block
# would otherwise be installed and reported as success.
validate_certificate_file() {
    local file="$1" begin end other block n=0
    if grep -q 'PRIVATE KEY' "$file"; then
        log_error "The certificate input contains a private key. Pass the CA certificate only; a key must never go into the system trust store."
        exit 1
    fi
    other=$(tr -d '\r' < "$file" | grep -E '^-----BEGIN ' | grep -vx -- '-----BEGIN CERTIFICATE-----' || true)
    if [ -n "$other" ]; then
        log_error "The certificate input contains a PEM block that is not a certificate: ${other%%$'\n'*}"
        exit 1
    fi
    begin=$(tr -d '\r' < "$file" | grep -cx -- '-----BEGIN CERTIFICATE-----' || true)
    end=$(tr -d '\r' < "$file" | grep -cx -- '-----END CERTIFICATE-----' || true)
    if [ "$begin" -eq 0 ]; then
        log_error "Invalid certificate format - no -----BEGIN CERTIFICATE----- line found"
        exit 1
    fi
    if [ "$begin" -ne "$end" ]; then
        log_error "Invalid certificate format - $begin BEGIN CERTIFICATE line(s) but $end END CERTIFICATE line(s)"
        exit 1
    fi
    if ! command -v openssl >/dev/null 2>&1; then
        log_error "openssl is required to validate the certificate but was not found on PATH"
        exit 1
    fi
    tr -d '\r' < "$file" | awk -v dir="$TEMP_DIR" '
        /^-----BEGIN CERTIFICATE-----$/ { n++; f = sprintf("%s/block-%05d.pem", dir, n); inb = 1 }
        inb { print > f }
        /^-----END CERTIFICATE-----$/ { if (inb) close(f); inb = 0 }'
    for block in "$TEMP_DIR"/block-*.pem; do
        n=$((n + 1))
        if ! openssl x509 -noout -in "$block" >/dev/null 2>&1; then
            log_error "Invalid certificate format - certificate $n of $begin could not be parsed by openssl"
            exit 1
        fi
    done
    CERT_COUNT="$begin"
}

# Every check that can reject an input runs here, before anything is downloaded or
# installed, so a bad value fails the step without side effects.

# Detect certificate source type automatically
CERT_TYPE=$(detect_certificate_type "$INPUT_CERTIFICATE")
log_debug "Auto-detected certificate type: $CERT_TYPE"

case "$CERT_TYPE" in
    "insecure-url")
        log_error "certificate URL uses http://: $(redact_url "$INPUT_CERTIFICATE")"
        log_error "A CA certificate fetched over plain HTTP can be replaced in transit, and it becomes trusted for every TLS connection in the job. Use an https:// URL."
        exit 1
        ;;
    "unknown")
        log_error "Could not determine certificate source type"
        log_error ""
        log_error "The certificate input should be one of:"
        log_error "  1. A URL starting with https://"
        log_error "     Example: https://pki.company.com/ca.crt"
        log_error ""
        log_error "  2. A file path (relative or absolute) to an existing certificate file"
        log_error "     Example: certs/ca.crt or /path/to/certificate.crt"
        log_error ""
        log_error "  3. Inline certificate content containing -----BEGIN CERTIFICATE----- markers"
        log_error "     Example: Content from GitHub Secrets or workflow variables"
        log_error ""
        log_error "Received input (first 100 chars): ${INPUT_CERTIFICATE:0:100}..."
        exit 1
        ;;
esac

CERT_NAME="$INPUT_CERTIFICATE_NAME"
# The name becomes a path segment under /usr/local/share/ca-certificates and is copied there
# with sudo, so a traversing value is a root-privileged write to an arbitrary path. Reject
# separators and dot segments rather than trying to sanitise them.
case "$CERT_NAME" in
    */*|*\\*|.|..)
        log_error "certificate-name must be a bare filename: got '$CERT_NAME'"
        exit 1
        ;;
esac
# update-ca-certificates only reads *.crt files; any other name is installed but never trusted.
if [ -n "$CERT_NAME" ]; then
    case "$CERT_NAME" in
        ?*.crt) ;;
        *)
            log_error "certificate-name must end in .crt (update-ca-certificates ignores any other file): got '$CERT_NAME'"
            exit 1
            ;;
    esac
fi
# buildkit-registries: the registry hosts BuildKit must trust the CA for. buildkitd.toml has
# one [registry."<host>"] table per host and no wildcard host, so the hosts must be named.
# Each host is interpolated into a quoted TOML key, so the shape is enforced instead of
# escaped: a DNS name or IPv4 address, or a bracketed IPv6 address, then an optional :port.
# None of those characters needs escaping inside a TOML basic string.
REGISTRY_HOSTS=()
if [ -n "$INPUT_BUILDKIT_REGISTRIES" ]; then
    _label='[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?'
    _host_re="^(${_label}(\\.${_label})*|\\[[0-9A-Fa-f:.]+\\])(:([0-9]{1,5}))?\$"
    while IFS= read -r _entry; do
        # Trim surrounding whitespace; skip blank entries (trailing comma, blank line).
        _entry="${_entry#"${_entry%%[![:space:]]*}"}"
        _entry="${_entry%"${_entry##*[![:space:]]}"}"
        [ -z "$_entry" ] && continue
        case "$_entry" in
            *'*'*)
                log_error "buildkit-registries: '$_entry' - BuildKit has no wildcard registry host; name each host"
                exit 1
                ;;
            *://*)
                log_error "buildkit-registries: '$_entry' - give the host[:port] only, without a scheme"
                exit 1
                ;;
        esac
        if ! [[ "$_entry" =~ $_host_re ]]; then
            log_error "buildkit-registries: '$_entry' is not a valid host[:port] (e.g. registry.example.com, registry.example.com:5000, 10.0.0.5:5443, [fd00::1]:5000)"
            exit 1
        fi
        _port="${BASH_REMATCH[6]}"
        if [ -n "$_port" ] && { [ "$((10#$_port))" -lt 1 ] || [ "$((10#$_port))" -gt 65535 ]; }; then
            log_error "buildkit-registries: '$_entry' has a port outside 1-65535"
            exit 1
        fi
        _dup=false
        for _seen in "${REGISTRY_HOSTS[@]}"; do
            [ "$_seen" = "$_entry" ] && _dup=true
        done
        [ "$_dup" = true ] || REGISTRY_HOSTS+=("$_entry")
    done < <(printf '%s\n' "$INPUT_BUILDKIT_REGISTRIES" | tr ',' '\n')
    log_debug "BuildKit registry hosts: ${REGISTRY_HOSTS[*]:-<none>}"
    if [ "$INPUT_GENERATE_BUILDKIT" != "true" ]; then
        log_warn "buildkit-registries is set but generate-buildkit is not 'true'; no buildkit.toml will be written"
    fi
fi

BUILDKIT_PATH="buildkit.toml"
BUILDKIT_MARKER="# Generated by ca-certificate-import-action"
if [ "$INPUT_GENERATE_BUILDKIT" = "true" ]; then
    # The certificate path is written into a TOML basic string in buildkit.toml. A quote or
    # backslash would end or escape that string, and a control character is not allowed in it.
    case "$CERT_NAME" in
        *[\"\\]*|*[[:cntrl:]]*)
            log_error "certificate-name may not contain a quote, a backslash or a control character when generate-buildkit is true: got '$CERT_NAME'"
            exit 1
            ;;
    esac

    # Interpolated inside a TOML double-quoted string. A quote in the value closes that
    # string and the rest is parsed as TOML -- verified: a crafted value injects a
    # [[worker.oci.registry]] mirror block, redirecting every image the build pulls.
    # A runtime name is an identifier, so require that shape instead of escaping.
    if [ -n "$INPUT_BUILDKIT_RUNTIME" ]; then
        case "$INPUT_BUILDKIT_RUNTIME" in
            *[!A-Za-z0-9._/-]*)
                log_error "buildkit-runtime may contain only letters, digits, dot, underscore, slash and hyphen: got '$INPUT_BUILDKIT_RUNTIME'"
                exit 1
                ;;
        esac
    fi

    # The file is written to the working directory, which is usually the caller's checkout.
    # Replace only a file this action generated (it carries the marker in its header), so a
    # buildkit.toml the repository owns is never silently overwritten.
    if [ -L "$BUILDKIT_PATH" ]; then
        log_error "$(pwd)/$BUILDKIT_PATH is a symlink; refusing to write through it"
        exit 1
    fi
    if [ -e "$BUILDKIT_PATH" ]; then
        _bk_head=$(head -n 3 "$BUILDKIT_PATH" 2>/dev/null || true)
        if [[ $'\n'"$_bk_head"$'\n' != *$'\n'"$BUILDKIT_MARKER"$'\n'* ]]; then
            log_error "$(pwd)/$BUILDKIT_PATH already exists and was not generated by this action; refusing to overwrite it. Move or remove it, or run this action from another working directory."
            exit 1
        fi
        log_debug "Replacing $BUILDKIT_PATH generated by an earlier run of this action"
    fi
fi

# Create temporary directory for certificate processing. The trap removes it on every exit
# path, including set -e failures.
TEMP_DIR=$(mktemp -d)
trap 'rm -rf "$TEMP_DIR"' EXIT
TEMP_CERT="$TEMP_DIR/certificate.pem"
log_debug "Created temporary directory: $TEMP_DIR"

# Acquire certificate based on auto-detected type
case "$CERT_TYPE" in
    "url")
        log_info "Auto-detected: URL source"
        log_info "Downloading certificate from: $(redact_url "$INPUT_CERTIFICATE")"
        log_debug "Using curl to download certificate..."
        CURL_FLAGS="-fsSL --proto =https --proto-redir =https"
        if [ "$INPUT_SKIP_CERTIFICATE_CHECK" = "true" ]; then
            log_warn "TLS certificate verification is disabled. This is a security risk and should only be used with trusted endpoints."
            CURL_FLAGS="$CURL_FLAGS -k"
        fi

        # shellcheck disable=SC2086  # CURL_FLAGS is built locally above from literals
        # (plus "-k" when skip-certificate-check is set) and must word-split into
        # separate arguments. It is never attacker-influenced.
        if ! curl $CURL_FLAGS -o "$TEMP_CERT" "$INPUT_CERTIFICATE"; then
            log_error "Failed to download certificate from URL: $(redact_url "$INPUT_CERTIFICATE")"
            log_error "Please verify the URL is accessible and correct"
            exit 1
        fi

        log_info "Certificate downloaded successfully"
        log_debug "Downloaded file size: $(stat -c%s "$TEMP_CERT" 2>/dev/null || stat -f%z "$TEMP_CERT" 2>/dev/null) bytes"
        ;;

    "inline")
        log_info "Auto-detected: Inline certificate content"
        log_debug "Certificate content length: ${#INPUT_CERTIFICATE} characters"
        # printf %s preserves backslashes and leading dashes (e.g. -----BEGIN)
        # that `echo` with some shells/flags can mangle.
        printf '%s\n' "$INPUT_CERTIFICATE" > "$TEMP_CERT"
        ;;

    "file")
        log_info "Auto-detected: File path source"
        log_info "Using certificate file: $INPUT_CERTIFICATE"
        log_debug "Source file size: $(stat -c%s "$INPUT_CERTIFICATE" 2>/dev/null || stat -f%z "$INPUT_CERTIFICATE" 2>/dev/null) bytes"
        cp "$INPUT_CERTIFICATE" "$TEMP_CERT"
        ;;
esac

# Show certificate preview in verbose mode
if [ "$INPUT_VERBOSE" = "true" ]; then
    log_debug "Certificate content preview (first 3 lines):"
    head -n 3 "$TEMP_CERT" | sed 's/^/  /'
    log_debug "Certificate content preview (last 2 lines):"
    tail -n 2 "$TEMP_CERT" | sed 's/^/  /'
fi

# Validate certificate format
log_debug "Validating certificate format..."
validate_certificate_file "$TEMP_CERT"
log_info "Certificate format validated ($CERT_COUNT certificate(s))"

# Show certificate details in verbose mode
if [ "$INPUT_VERBOSE" = "true" ]; then
    log_debug "Certificate details (first certificate):"
    openssl x509 -in "$TEMP_CERT" -noout -subject -issuer -dates 2>/dev/null || true
    log_debug "Number of certificates in file: $CERT_COUNT"
fi

# The default name is derived from the content, so two different CAs imported in one job
# never share a name (a timestamp collides within the same second), and re-importing the
# same CA replaces its earlier copy instead of adding another.
if [ -z "$CERT_NAME" ]; then
    CERT_NAME="custom-ca-$(sha256sum "$TEMP_CERT" | cut -c1-16).crt"
    log_info "No certificate name provided, using: $CERT_NAME"
else
    log_debug "Using provided certificate name: $CERT_NAME"
fi

# Install to system CA store
log_info "Installing certificate to system CA store"

# Create directory if it doesn't exist
if [ ! -d /usr/local/share/ca-certificates ]; then
    log_info "Creating /usr/local/share/ca-certificates directory"
    log_debug "Directory does not exist, creating with sudo..."
    run_privileged mkdir -p /usr/local/share/ca-certificates
else
    log_debug "Directory /usr/local/share/ca-certificates already exists"
fi

# Copy certificate
SYSTEM_CERT_PATH="/usr/local/share/ca-certificates/$CERT_NAME"
log_debug "Copying certificate to: $SYSTEM_CERT_PATH"
run_privileged cp "$TEMP_CERT" "$SYSTEM_CERT_PATH"
log_info "Certificate copied to: $SYSTEM_CERT_PATH"

# Verify copy
if [ "$INPUT_VERBOSE" = "true" ]; then
    if [ -f "$SYSTEM_CERT_PATH" ]; then
        log_debug "Certificate file exists at destination"
        log_debug "Destination file size: $(stat -c%s "$SYSTEM_CERT_PATH" 2>/dev/null || stat -f%z "$SYSTEM_CERT_PATH" 2>/dev/null) bytes"
    else
        log_warn "Certificate file not found at destination (might be a permission issue)"
    fi
fi

# Update CA certificates
log_info "Updating system CA certificates"
log_debug "Running update-ca-certificates..."
if [ "$INPUT_VERBOSE" = "true" ]; then
    run_privileged update-ca-certificates -v
else
    run_privileged update-ca-certificates
fi

log_info "System CA certificates updated successfully"

# Generate buildkit.toml if requested
if [ "$INPUT_GENERATE_BUILDKIT" = "true" ]; then
    log_info "Generating buildkit.toml configuration file"

    if [ "${#REGISTRY_HOSTS[@]}" -gt 0 ]; then
        # ca names the file on THIS host. buildx create --config (which setup-buildx-action's
        # buildkitd-config input runs) reads every registry ca/keypair file from the host,
        # copies it into the builder under /etc/buildkit/certs/<host>/ and rewrites the path.
        {
            printf '# BuildKit daemon configuration (buildkitd.toml)\n'
            printf '%s\n' "$BUILDKIT_MARKER"
            printf '# Certificate: %s\n' "$SYSTEM_CERT_PATH"
            for _host in "${REGISTRY_HOSTS[@]}"; do
                printf '\n[registry."%s"]\n  ca = ["%s"]\n' "$_host" "$SYSTEM_CERT_PATH"
            done
        } > "$BUILDKIT_PATH"
        log_info "buildkit.toml trusts the CA for: ${REGISTRY_HOSTS[*]}"
    else
        # Kept for @v3 callers that set no hosts. BuildKit does not recognise these keys and
        # ignores them, so this file does NOT make BuildKit trust the CA.
        log_warn "generate-buildkit is true but buildkit-registries is empty."
        echo "::warning title=buildkit-registries not set::The generated buildkit.toml uses keys BuildKit ignores, so BuildKit will not trust this CA and a push to the private registry fails with 'x509: certificate signed by unknown authority'. Set buildkit-registries to the registry host(s), e.g. 'registry.example.com:5000'."
        cat > "$BUILDKIT_PATH" << EOF
# Docker BuildKit configuration
$BUILDKIT_MARKER
# Certificate: $SYSTEM_CERT_PATH
# WARNING: buildkit-registries was not set. BuildKit ignores the keys below,
# so it does not trust this CA. Set buildkit-registries to fix this.

[worker.oci]
  # Custom CA certificates for Docker builds
  image = "moby/buildkit:latest"

  # Registry configurations with custom CA
  [[worker.oci.registry]]
    mirrors = ["*"]

    # Use custom CA certificate for all registries
    [worker.oci.registry.tls]
      ca = ["$SYSTEM_CERT_PATH"]

  # Additional registry-specific configurations can be added here
  # Example for Docker Hub:
  # [[worker.oci.registry]]
  #   mirrors = ["docker.io"]
  #   [worker.oci.registry.tls]
  #     ca = ["$SYSTEM_CERT_PATH"]
EOF
    fi

    # Add runtime configuration only if specified (validated above, before anything was
    # installed). runtime is a table in buildkitd.toml. The former
    # `[worker.containerd] runtime = "..."` string made buildx create --config fail:
    # "cannot decode TOML string into struct field config.ContainerdConfig.Runtime".
    if [ -n "$INPUT_BUILDKIT_RUNTIME" ]; then
        cat >> "$BUILDKIT_PATH" << EOF

# Container runtime for BuildKit's containerd worker
[worker.containerd.runtime]
  name = "$INPUT_BUILDKIT_RUNTIME"
EOF
    fi

    log_info "buildkit.toml generated at: $BUILDKIT_PATH"

    if [ "$INPUT_VERBOSE" = "true" ]; then
        log_debug "buildkit.toml content:"
        sed 's/^/  /' "$BUILDKIT_PATH"
    fi

    # Set buildkit path output
    write_output "buildkit-path" "$(pwd)/$BUILDKIT_PATH"
    log_debug "Output set: buildkit-path=$(pwd)/$BUILDKIT_PATH"
else
    log_debug "buildkit.toml generation disabled (INPUT_GENERATE_BUILDKIT=false)"
fi

# Set outputs
log_debug "Setting GitHub Action outputs..."
write_output "certificate-path" "$SYSTEM_CERT_PATH"
write_output "certificate-name" "$CERT_NAME"
log_debug "Outputs set: certificate-path=$SYSTEM_CERT_PATH, certificate-name=$CERT_NAME"

if [ "$INPUT_VERBOSE" = "true" ]; then
    echo ""
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${GREEN}✓ Certificate installation completed successfully${NC}"
    echo -e "${BLUE}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    log_debug "Final certificate location: $SYSTEM_CERT_PATH"
    log_debug "Certificate is now trusted by Docker and system tools"
    if [ "$INPUT_GENERATE_BUILDKIT" = "true" ]; then
        log_debug "buildkit.toml generated at: $(pwd)/$BUILDKIT_PATH"
        log_debug "Use this file to configure Docker BuildKit with custom CA certificates"
    fi
    echo ""
else
    log_info "✓ Certificate installation completed successfully"
fi
