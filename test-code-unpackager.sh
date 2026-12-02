#!/bin/bash

# Test script for code-unpackager

# Number of failed tests
failures=0

# Function to run the code-unpackager with given options and compare the output
run_test() {
    local test_name="$1"
    local options="$2"
    local expected_output_pattern="$3"

    echo "Running test: $test_name"

    output=$(./code-unpackager $options 2>&1)

    if [[ "$output" =~ $expected_output_pattern ]]; then
        echo "Test passed: $test_name"
    else
        echo "Test failed: $test_name"
        failures=$((failures + 1))
        echo "Expected output pattern:"
        echo "$expected_output_pattern"
        echo "Actual output:"
        echo "$output"
    fi
    echo "------------------------"
}

# Function to report the result of a check
check() {
    local test_name="$1"
    shift
    if "$@"; then
        echo "Test passed: $test_name"
    else
        echo "Test failed: $test_name"
        failures=$((failures + 1))
    fi
    echo "------------------------"
}

# Function to check that a command fails
fails() {
    ! "$@" > /dev/null 2>&1
}

# Directory for test files, outside the working tree
work_dir=$(mktemp -d) || exit 1

# Function to create a test JSON file
create_test_json() {
    cat << EOF > "$work_dir/test.json"
{
  "files": [
    {
      "filename": "test.txt",
      "content": "This is a test file.",
      "path": "/"
    },
    {
      "filename": "binary.bin",
      "content": null,
      "path": "/subdir/"
    },
    {
      "filename": "README",
      "content": "This is a README file without extension.",
      "path": "/"
    },
    {
      "filename": "LICENSE",
      "content": "This is a LICENSE file without extension.",
      "path": "/"
    }
  ]
}
EOF
}

# Function to cleanup test files and directories
cleanup() {
    rm -rf "$work_dir/test.json" "$work_dir/test_output"
}

# Function to compare two directories
same_tree() {
    diff -r "$1" "$2" > /dev/null
}

# Test case 1: Basic functionality
test_basic_functionality() {
    create_test_json
    local options="-j $work_dir/test.json -d $work_dir/test_output -s"
    local expected_output_pattern="Folder structure restored to: $work_dir/test_output"
    run_test "Basic functionality" "$options" "$expected_output_pattern"

    # Verify the created files
    if [[ -f "$work_dir/test_output/test.txt" && -f "$work_dir/test_output/subdir/binary.bin" && \
          -f "$work_dir/test_output/README" && -f "$work_dir/test_output/LICENSE" ]]; then
        echo "File structure verified."
    else
        echo "File structure verification failed."
        failures=$((failures + 1))
    fi

    # Verify file contents
    if [[ "$(cat "$work_dir"/test_output/test.txt)" == "This is a test file." && \
          "$(cat "$work_dir"/test_output/README)" == "This is a README file without extension." && \
          "$(cat "$work_dir"/test_output/LICENSE)" == "This is a LICENSE file without extension." ]]; then
        echo "File contents verified."
    else
        echo "File contents verification failed."
        failures=$((failures + 1))
    fi

    # Display the contents of the output directory
    echo "Contents of output directory:"
    ls -R "$work_dir/test_output"
}

# Test case 2: Missing required parameters
test_missing_parameters() {
    local options=""
    local expected_output_pattern="Error: Both JSON file path and destination directory are required."
    run_test "Missing required parameters" "$options" "$expected_output_pattern"
}

# Test case 3: Non-existent JSON file
test_nonexistent_json() {
    local options="-j nonexistent.json -d $work_dir/test_output"
    local expected_output_pattern="Error: JSON file 'nonexistent.json' does not exist."
    run_test "Non-existent JSON file" "$options" "$expected_output_pattern"
}

# Test case 4: Displaying version information
test_version_info() {
    local options="-v"
    local expected_output_pattern="Code Unpackager for Language Models - Version"
    run_test "Displaying version information" "$options" "$expected_output_pattern"
}

# Test case 5: Displaying help information
test_help_info() {
    local options="-h"
    local expected_output_pattern="Usage: ./code-unpackager -j <json_file> -d <destination_directory> \\[options\\]"
    run_test "Displaying help information" "$options" "$expected_output_pattern"
}

# Test case 6: Invalid JSON structure
test_invalid_json() {
    echo "Invalid JSON" > "$work_dir/invalid.json"
    local options="-j $work_dir/invalid.json -d $work_dir/test_output"
    local expected_output_pattern="Error: JSON structure is invalid or does not contain any files."
    run_test "Invalid JSON structure" "$options" "$expected_output_pattern"
    rm -f "$work_dir/invalid.json"
}

# Test case 7: Entries that point outside the destination are rejected
test_path_traversal() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    mkdir -p "$temp_dir/dest"
    cat << 'EOF' > "$temp_dir/traversal.json"
{"files": [
  {"filename": "safe.txt", "content": "safe", "path": "/"},
  {"filename": "escaped.txt", "content": "escaped", "path": "/../"}
]}
EOF
    cat << 'EOF' > "$temp_dir/traversal_name.json"
{"files": [{"filename": "../escaped.txt", "content": "escaped", "path": "/"}]}
EOF
    local options="-j $temp_dir/traversal.json -d $temp_dir/dest -s"
    local expected_output_pattern="Error: Invalid file entry in JSON"
    run_test "Path traversal in path" "$options" "$expected_output_pattern"
    options="-j $temp_dir/traversal_name.json -d $temp_dir/dest -s"
    run_test "Path traversal in filename" "$options" "$expected_output_pattern"
    check "Nothing is written when an entry is rejected" \
        test -z "$(find "$temp_dir" -type f -not -name '*.json')"
    rm -rf "$temp_dir"
}

# Test case 8: Round trip with code-packager restores files exactly
test_round_trip() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    mkdir -p "$temp_dir/src/sub"
    printf 'no trailing newline' > "$temp_dir/src/noeol.txt"
    printf 'z' > "$temp_dir/src/one_byte.txt"
    printf 'trailing blank lines\n\n\n' > "$temp_dir/src/sub/blank.txt"
    printf 'quote\n' > "$temp_dir/src/sub/it's.txt"
    ./code-packager -t "$temp_dir/src" -o "$temp_dir/packed.json" > /dev/null
    ./code-unpackager -j "$temp_dir/packed.json" -d "$temp_dir/restored" -s > /dev/null
    check "Round trip restores files exactly" same_tree "$temp_dir/src" "$temp_dir/restored"
    rm -rf "$temp_dir"
}

# Test case 9: Symbolic links in the destination are not followed
test_symlink_in_destination() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    mkdir -p "$temp_dir/outside" "$temp_dir/dest"
    echo "original" > "$temp_dir/outside/target"
    ln -s ../outside/target "$temp_dir/dest/link.txt"
    ln -s ../outside "$temp_dir/dest/linked_dir"
    cat << 'EOF' > "$temp_dir/file_link.json"
{"files": [{"filename": "link.txt", "content": "overwritten", "path": "/"}]}
EOF
    cat << 'EOF' > "$temp_dir/dir_link.json"
{"files": [{"filename": "new.txt", "content": "created", "path": "/linked_dir/"}]}
EOF
    local expected_output_pattern="Error: Refusing to write through a symbolic link"
    run_test "Symbolic link as the file" "-j $temp_dir/file_link.json -d $temp_dir/dest -s" "$expected_output_pattern"
    run_test "Symbolic link as a directory" "-j $temp_dir/dir_link.json -d $temp_dir/dest -s" "$expected_output_pattern"
    check "Nothing is written through symbolic links" \
        test "$(cat "$temp_dir/outside/target")" = "original" -a ! -e "$temp_dir/outside/new.txt"
    rm -rf "$temp_dir"
}

# Test case 10: Malformed entries are rejected
test_malformed_entries() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    local expected_output_pattern="Error: JSON structure is invalid or does not contain any files."
    local json
    local i=0
    for json in '{"files": "abc"}' \
                '{"files": [{"filename": "a", "content": 27, "path": "/"}]}' \
                '{"files": [{"filename": "a", "path": "/"}]}' \
                '{"files": [{"filename": 1, "content": "x", "path": "/"}]}' \
                '{"files": [{"filename": "ab\u0000cd", "content": "x", "path": "/"}]}' \
                '{"files": [{"filename": "a", "content": "x", "path": "/new\nline/"}]}' \
                '{"files": [{"filename": "a", "content": "x", "path": "/"}]} {"files": [{"filename": "b", "content": "x", "path": "/"}]}'; do
        i=$((i + 1))
        printf '%s\n' "$json" > "$temp_dir/malformed.json"
        run_test "Malformed entries are rejected ($i)" "-j $temp_dir/malformed.json -d $temp_dir/dest -s" "$expected_output_pattern"
        check "Malformed entries exit with an error ($i)" \
            fails ./code-unpackager -j "$temp_dir/malformed.json" -d "$temp_dir/dest" -s
    done
    check "Nothing is written for malformed entries" test ! -e "$temp_dir/dest"
    rm -rf "$temp_dir"
}

# Test case 11: A failed write exits with an error
test_write_failure() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    cat << 'EOF' > "$temp_dir/conflict.json"
{"files": [
  {"filename": "a", "content": "file", "path": "/"},
  {"filename": "b", "content": "file under a", "path": "/a/"}
]}
EOF
    check "A failed directory creation exits with an error" \
        fails ./code-unpackager -j "$temp_dir/conflict.json" -d "$temp_dir/dest" -s
    mkdir -p "$temp_dir/dest2/a"
    cat << 'EOF' > "$temp_dir/directory.json"
{"files": [{"filename": "a", "content": "file", "path": "/"}]}
EOF
    check "A failed file write exits with an error" \
        fails ./code-unpackager -j "$temp_dir/directory.json" -d "$temp_dir/dest2" -s
    rm -rf "$temp_dir"
}

# Clean up before running tests
cleanup

# Run all test cases
test_basic_functionality
test_missing_parameters
test_nonexistent_json
test_version_info
test_help_info
test_invalid_json
test_path_traversal
test_round_trip
test_symlink_in_destination
test_malformed_entries
test_write_failure

# Clean up after running tests
cleanup
rmdir "$work_dir"

echo "Tests completed. All test files and directories have been removed."
echo "Failures: $failures"
[ "$failures" -eq 0 ]
