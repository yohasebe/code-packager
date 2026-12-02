### Change Log

- [Dec 02, 2026] Fixed binary detection of very small and non-UTF-8 files, target directories given as a symbolic link or with a trailing slash or quotes, and restoration through symbolic links in the destination or from malformed entries; unreadable files and names with a newline are skipped with a warning; file is no longer required
- [Dec 02, 2026] Fixed -m option, filenames containing quotes, exact restoration of file contents, and rejection of entries that point outside the destination directory
- [Nov 10, 2024] Added support for including/excluding specific filenames using -I and -E options
- [Sep 15, 2024] code-unpacker added
- [Jun 22, 2024] max_depth option added
- [May 01, 2024] initial commit
