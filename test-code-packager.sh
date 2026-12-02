#!/bin/bash

# Test script for code-packager

# Number of failed tests
failures=0

# Function to run the code-packager with given options and compare the output
run_test() {
    local test_name="$1"
    local options="$2"
    local expected_output_pattern="$3"

    echo "Running test: $test_name"

    output=$(./code-packager $options 2>&1) 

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

# Function to validate JSON structure
validate_json() {
    local json_file="$1"
    if ! jq empty "$json_file" > /dev/null; then
        echo "Error: Invalid JSON structure in '$json_file'."
        exit 1
    fi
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

# Get the current directory
current_dir=$(pwd)

# Test case 1: Including multiple file types
test_include_multiple_types() {
    local options="-t $current_dir -o code.json -i .sh -i .md -s 2048 -z 1"
    local expected_output_pattern=$'Output file zipped: code.zip\nJSON output saved to: code.json\nDirectory tree:'
    run_test "Including multiple file types" "$options" "$expected_output_pattern"
    validate_json "code.json"
}

# Test case 2: Excluding specific file types (without inclusion)
test_exclude_specific_types() {
    local options="-t $current_dir -o code.json -e .txt -e .md -d 1"
    local expected_output_pattern=$'JSON output saved to: code.json\nDirectory tree:'
    run_test "Excluding specific file types (without inclusion)" "$options" "$expected_output_pattern"
    validate_json "code.json"
}

# Test case 3: Packaging all file types
test_package_all_types() {
    local options="-t $current_dir -o code.json -s 10240 -g 0"
    local expected_output_pattern=$'JSON output saved to: code.json\nDirectory tree:'
    run_test "Packaging all file types" "$options" "$expected_output_pattern"
    validate_json "code.json"
}

# Test case 4: Missing required parameters
test_missing_parameters() {
    local options=""
    local expected_output_pattern=$'Directory path is required.\nUsage: ./code-packager -t <directory_path> -o <output_file> \\[options\\]'
    run_test "Missing required parameters" "$options" "$expected_output_pattern"
}

# Test case 5: Displaying version information
test_version_info() {
    local options="-v"
    local expected_output_pattern="Code Packager for Language Models - Version"
    run_test "Displaying version information" "$options" "$expected_output_pattern"
}

# Test case 6: Displaying help information
test_help_info() {
    local options="-h"
    local expected_output_pattern="Usage: ./code-packager -t <directory_path> -o <output_file> \\[options\\]"
    run_test "Displaying help information" "$options" "$expected_output_pattern"
}

# Test case 7: Empty directory
test_empty_dir() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    local options="-t $temp_dir -o empty_dir.json"
    local expected_output_pattern=$'JSON output saved to: empty_dir.json\nDirectory tree:'
    run_test "Empty directory" "$options" "$expected_output_pattern"
    validate_json "empty_dir.json"
    rm -rf "$temp_dir" # Cleanup
}

# Test case 8: Respecting .gitignore
test_gitignore() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    git init -q "$temp_dir"
    touch "$temp_dir/ignored.txt" "$temp_dir/kept.txt"
    echo "ignored.txt" > "$temp_dir/.gitignore"
    local options="-t $temp_dir -o gitignore_test.json"
    local expected_output_pattern=$'JSON output saved to: gitignore_test.json\nDirectory tree:'
    run_test "Respecting .gitignore" "$options" "$expected_output_pattern"
    validate_json "gitignore_test.json"
    check "Files ignored by .gitignore are excluded" \
        jq -e '[.files[].filename] == ["kept.txt"]' gitignore_test.json
    rm -rf "$temp_dir" # Cleanup
}

# Test case 9: Invalid input option
test_invalid_option() {
    local options="-t . -o output.json -x invalid_option"
    local expected_output_pattern="^.*: illegal option -- x"
    run_test "Invalid input option" "$options" "$expected_output_pattern"
}

# Test case 10: Output directory specified
test_output_directory() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    local options="-t $current_dir -o $temp_dir"
    local expected_output_pattern=$'JSON output saved to: '"$temp_dir/$(basename "$current_dir").json"$'\nDirectory tree:'
    run_test "Output directory specified" "$options" "$expected_output_pattern"
    validate_json "$temp_dir/$(basename "$current_dir").json"
    rm -rf "$temp_dir" # Cleanup
}

# Test case 11: Limiting search depth
test_max_depth() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    mkdir -p "$temp_dir/sub"
    touch "$temp_dir/top.txt" "$temp_dir/sub/nested.txt"
    local options="-t $temp_dir -o code.json -m 1"
    local expected_output_pattern=$'JSON output saved to: code.json\nDirectory tree:'
    run_test "Limiting search depth" "$options" "$expected_output_pattern"
    validate_json "code.json"
    check "Limiting search depth excludes nested files" \
        test "$(jq -r '[.files[].filename] | join(",")' code.json)" = "top.txt"
    rm -rf "$temp_dir"
}

# Test case 12: Including specific filenames
test_include_specific_filenames() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    touch "$temp_dir/README.md" "$temp_dir/LICENSE"
    touch "$temp_dir/other.md"
    local options="-t $temp_dir -o code.json -I README.md -I LICENSE"
    local expected_output_pattern=$'JSON output saved to: code.json\nDirectory tree:'
    run_test "Including specific filenames" "$options" "$expected_output_pattern"
    validate_json "code.json"
    check "Only the specified filenames are included" \
        jq -e '[.files[].filename] | sort == ["LICENSE", "README.md"]' code.json
    rm -rf "$temp_dir"
}

# Test case 13: Excluding specific filenames
test_exclude_specific_filenames() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    touch "$temp_dir/README.md" "$temp_dir/LICENSE" "$temp_dir/test.txt"
    touch "$temp_dir/notes.md" "$temp_dir/data.csv"
    local options="-t $temp_dir -o code.json -E README.md -E LICENSE -e .csv"
    local expected_output_pattern=$'JSON output saved to: code.json\nDirectory tree:'
    run_test "Excluding specific filenames" "$options" "$expected_output_pattern"
    validate_json "code.json"
    check "Specified filenames and extensions are excluded" \
        jq -e '[.files[].filename] | sort == ["notes.md", "test.txt"]' code.json
    rm -rf "$temp_dir"
}

# Test case 14: Combining extensions and filenames
test_combine_extensions_and_filenames() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    touch "$temp_dir/test.py" "$temp_dir/README.md" "$temp_dir/LICENSE"
    local options="-t $temp_dir -o code.json -i .py -I README.md -E LICENSE"
    local expected_output_pattern=$'JSON output saved to: code.json\nDirectory tree:'
    run_test "Combining extensions and filenames" "$options" "$expected_output_pattern"
    validate_json "code.json"
    check "Included extensions and filenames are packaged" \
        jq -e '[.files[].filename] | sort == ["README.md", "test.py"]' code.json
    rm -rf "$temp_dir"
}

# Test case 15: Case sensitivity test
test_case_sensitivity() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    touch "$temp_dir/readme.md"
    local options="-t $temp_dir -o code.json -I README.md"
    local expected_output_pattern=$'JSON output saved to: code.json\nDirectory tree:'
    run_test "Case sensitivity" "$options" "$expected_output_pattern"
    validate_json "code.json"
    check "Filenames are matched case-sensitively" \
        jq -e '.files == []' code.json
    rm -rf "$temp_dir"
}

# Test case 16: Non-existent filename
test_nonexistent_filename() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    touch "$temp_dir/unrelated.txt"
    local options="-t $temp_dir -o code.json -I NONEXISTENT"
    local expected_output_pattern=$'JSON output saved to: code.json\nDirectory tree:'
    run_test "Non-existent filename" "$options" "$expected_output_pattern"
    validate_json "code.json"
    check "A non-existent filename matches nothing" \
        jq -e '.files == []' code.json
    rm -rf "$temp_dir"
}

# Test case 17: Filenames with quotes and spaces
test_special_filenames() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    touch "$temp_dir/it's.txt" "$temp_dir/q\"uote.txt" "$temp_dir/sp ace.txt"
    local options="-t $temp_dir -o code.json"
    local expected_output_pattern=$'JSON output saved to: code.json\nDirectory tree:'
    run_test "Filenames with quotes and spaces" "$options" "$expected_output_pattern"
    validate_json "code.json"
    check "Filenames with quotes and spaces are all packaged" \
        test "$(jq -r '[.files[].filename] | sort | join(",")' code.json)" = "it's.txt,q\"uote.txt,sp ace.txt"
    rm -rf "$temp_dir"
}

# Test case 18: Invalid option exits with an error
test_invalid_option_exit_status() {
    check "Invalid option exits with an error" \
        bash -c '! ./code-packager -t . -o output.json -x > /dev/null 2>&1'
}

# Test case 19: Invalid max depth
test_invalid_max_depth() {
    local options="-t . -o output.json -m x"
    local expected_output_pattern="Error: Invalid value for -m option."
    run_test "Invalid max depth" "$options" "$expected_output_pattern"
}

# Test case 20: Binary detection
test_binary_detection() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    printf 'z' > "$temp_dir/one_byte.txt"
    printf 'caf\xc3\xa9\n' > "$temp_dir/utf8.txt"
    printf 'a\000b' > "$temp_dir/nul.bin"
    printf '\xff\xfe' > "$temp_dir/invalid.bin"
    printf '\xf4\x90\x80\x80' > "$temp_dir/out_of_range.bin"
    ./code-packager -t "$temp_dir" -o code.json > /dev/null
    check "Small and UTF-8 text files keep their contents" \
        jq -e '[.files[] | select(.content != null) | [.filename, .content]] | sort
               == [["one_byte.txt", "z"], ["utf8.txt", "caf\u00e9\n"]]' code.json
    check "NUL bytes and invalid UTF-8 are treated as binary" \
        jq -e '[.files[] | select(.content == null) | .filename] | sort
               == ["invalid.bin", "nul.bin", "out_of_range.bin"]' code.json
    rm -rf "$temp_dir"
}

# Test case 21: Unreadable files are skipped with a warning
test_unreadable_file() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    echo "hidden" > "$temp_dir/unreadable.txt"
    echo "public" > "$temp_dir/readable.txt"
    chmod 000 "$temp_dir/unreadable.txt"
    if [ -r "$temp_dir/unreadable.txt" ]; then
        echo "Test skipped: Unreadable files (the file is readable by this user)"
        echo "------------------------"
    else
        local options="-t $temp_dir -o code.json"
        local expected_output_pattern="Warning: Cannot read '.*unreadable.txt'; skipped."
        run_test "Unreadable files are reported" "$options" "$expected_output_pattern"
        check "Unreadable files are skipped" \
            jq -e '[.files[].filename] == ["readable.txt"]' code.json
    fi
    chmod 644 "$temp_dir/unreadable.txt"
    rm -rf "$temp_dir"
}

# Test case 22: Trailing slash on the target directory
test_trailing_slash() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    mkdir -p "$temp_dir/sub"
    touch "$temp_dir/top.txt" "$temp_dir/sub/nested.txt"
    ./code-packager -t "$temp_dir/" -o code.json > /dev/null
    check "Trailing slash on the target directory keeps relative paths" \
        jq -e '[.files[] | .path + .filename] | sort == ["/sub/nested.txt", "/top.txt"]' code.json
    rm -rf "$temp_dir"
}

# Test case 23: Quotes and shell syntax in the directory and filter
test_shell_syntax_in_names() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    mkdir -p "$temp_dir/two\"words"
    touch "$temp_dir/two\"words/f\$(x)" "$temp_dir/two\"words/other"
    ./code-packager -t "$temp_dir/two\"words" -o code.json -I 'f$(x)' > /dev/null 2>&1
    check "Quotes and shell syntax in names are taken literally" \
        jq -e '[.files[].filename] == ["f$(x)"]' code.json
    rm -rf "$temp_dir"
}

# Test case 24: Target directory given as a symbolic link
test_symlinked_target() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    mkdir -p "$temp_dir/real/sub"
    touch "$temp_dir/real/top.txt" "$temp_dir/real/sub/nested.txt"
    ln -s real "$temp_dir/link"
    local target
    local i=0
    for target in "$temp_dir/link" "$temp_dir/link/"; do
        i=$((i + 1))
        check "Symbolic link as the target directory ($(basename "$target")${target##*link}) succeeds" \
            ./code-packager -t "$target" -o "$temp_dir/link$i.json"
        check "Symbolic link as the target directory ($(basename "$target")${target##*link}) packages its files" \
            jq -e '[.files[] | .path + .filename] | sort == ["/sub/nested.txt", "/top.txt"]' "$temp_dir/link$i.json"
    done
    rm -rf "$temp_dir"
}

# Test case 25: Names with a newline are skipped with a warning
test_newline_in_name() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    echo "kept" > "$temp_dir/keep"
    touch "$temp_dir/a"$'\n'"b"
    local options="-t $temp_dir -o code.json"
    local expected_output_pattern="Warning: Name contains a newline: '.*a"$'\n'"b'; skipped."
    run_test "Names with a newline are reported" "$options" "$expected_output_pattern"
    check "Names with a newline are skipped" \
        jq -e '[.files[].filename] == ["keep"]' code.json
    check "Packages without names with a newline can be restored" \
        ./code-unpackager -j code.json -d "$temp_dir/restored" -s
    check "Restored files match the originals" \
        cmp -s "$temp_dir/keep" "$temp_dir/restored/keep"
    rm -rf "$temp_dir"
}

# Test case 26: A newline above the target directory does not matter
test_newline_above_target() {
    local temp_dir
    temp_dir=$(mktemp -d) || exit 1
    mkdir -p "$temp_dir/first"$'\n'"second/src"
    touch "$temp_dir/first"$'\n'"second/src/keep.txt"
    ./code-packager -t "$temp_dir/first"$'\n'"second/src" -o code.json > /dev/null 2>&1
    check "A newline above the target directory does not skip files" \
        jq -e '[.files[].filename] == ["keep.txt"]' code.json
    rm -rf "$temp_dir"
}

# Cleanup function to remove generated files
cleanup() {
    rm -f code.json code.zip empty_dir.json gitignore_test.json output.json
}

# Run all test cases
test_include_multiple_types
test_exclude_specific_types
test_package_all_types
test_missing_parameters
test_version_info
test_help_info
test_empty_dir
test_gitignore
test_invalid_option
test_output_directory
test_max_depth
test_include_specific_filenames
test_exclude_specific_filenames
test_combine_extensions_and_filenames
test_case_sensitivity
test_nonexistent_filename
test_special_filenames
test_invalid_option_exit_status
test_invalid_max_depth
test_binary_detection
test_unreadable_file
test_trailing_slash
test_shell_syntax_in_names
test_symlinked_target
test_newline_in_name
test_newline_above_target

# Cleanup generated files
cleanup

echo "Failures: $failures"
[ "$failures" -eq 0 ]
