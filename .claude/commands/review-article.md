---
description: Review and edit an article from a pull request
arguments:
  - name: pr_number
    description: Pull request number to review
    required: true
---

# Article Review Workflow

You are helping to review and edit a Perl Advent Calendar article. The PR branch should
already be checked out in the current directory (e.g. with `gh pr checkout {pr_number}`).
Follow this workflow step-by-step:

## Step 1: Identify the Article

1. Use `gh pr diff {pr_number}` to find which article file(s) were added or modified
2. Identify the main article file (usually in `YYYY/incoming/*.pod` or `YYYY/articles/*.pod`); later steps refer to its path as `{article_file}`. If more than one `.pod` file could be the main article, ask the user which one. Review only this file; if the PR changes other files (other `.pod` files, images, etc.), list them and tell the user they weren't reviewed
3. Read the article file
4. Display a brief summary:
   - Article title
   - Author
   - Topic/Module
   - File location
   - Word count

## Step 2: Analyze the Article

Perform a comprehensive review checking for:

### Grammar and Style
- Spelling errors
- Grammar issues
- Punctuation problems
- Sentence clarity
- Consistency in terminology

### POD Formatting
- Required headers present (Author, Title, Topic)
- Proper POD syntax
- **Code blocks have syntax highlighting**: Check if code blocks use syntax highlighting. Options include:
  - `=begin perl` / `=end perl` for Perl code blocks
  - Inline vim highlighting with `#!vim <language>` (e.g., `#!vim bash`, `#!vim perl`)
  - Code blocks using vim highlighting must have a 2-space indent
  - Plain indented code without highlighting should be flagged for author review
- **Markdown syntax in POD**: Flag any Markdown-style formatting that should be converted to POD:
  - Backticks around code/inline literals: `foo` should be C<foo>
  - Markdown links: `[text](url)` should be L<text|url>
  - Markdown headings: `## Heading` should be `=head2 Heading`
  - Markdown bold/italic: `**bold**` or `*italic*` should be B<bold> or I<italic>
  - Markdown code blocks: ` ```perl ` should be `=begin perl` / `=end perl`
- Links formatted correctly: Both `L<Module::Name>` and `L<text|url>` (POD) are acceptable
- Headings use correct levels (`=head2`, `=head3`)

### Technical Content
- Code examples are complete and make sense
- Module names are accurate
- Links to documentation are correct
- Christmas theme (if present) is appropriate

### Images
- If images are referenced, check they exist in the correct location
- Image paths are correct
- Alt text is present

## Step 3: Present Issues Interactively

For each issue found:

1. **Show the issue** with context:
   ```
   Issue #N: [Category: Grammar/POD/Style/Technical]

   Current text (line X):
   "original text with problem highlighted"

   Proposed fix:
   "corrected text"

   Reason: Brief explanation of why this change is suggested
   ```

2. **Ask for approval** with options:
   - **Accept** - Apply this fix
   - **Reject** - Skip this fix
   - **Modify** - Let me suggest a different fix
   - **Skip remaining** - Stop reviewing issues and go on to Step 4 and Step 4a,
     then the summary

3. **Keep track** of accepted/rejected changes

## Step 4: Apply Approved Changes

For each accepted change:
1. Use the Edit tool to apply the fix to the article file
2. Confirm the change was applied successfully

## Step 4a: Format Perl Code Blocks with perltidy

After applying all approved changes (this step also runs if the user chose
**Skip remaining** in Step 3), format each `=begin perl` / `=end perl` block.
Only format these blocks: not inline code in regular paragraphs, and not blocks in
other languages (e.g. `#!vim bash`).

1. Once, before the first block: create a scratch file with
   `mktemp "${TMPDIR:-/tmp}/perltidy-XXXXXX"` and use the path it prints
   literally in later commands (shell variables don't persist between tool calls).
   Below, `<scratch-file>` is that path.
2. Do the following for each `=begin perl` block, overwriting the same scratch
   file each time:
   - **Indent:** note the block's common leading indent. It varies between
     articles (0, 2 or 4 spaces, sometimes more), so record the block's actual
     indent rather than assuming one.
   - **Write:** write the block's code lines (between `=begin perl` and
     `=end perl`, without the surrounding blank lines) to `<scratch-file>` with
     that indent removed, so perltidy sees unindented code.
   - **Tidy:** run perltidy from the repo root, so it uses the repo's
     `.perltidyrc` (`-pbp -nst -se`) rather than `~/.perltidyrc`. Delete the old
     output first, and write the tidied code to a separate file so the exit
     status can't mix into it:
     ```bash
     cd "$(git rev-parse --show-toplevel)" && rm -f <scratch-file>.out && perltidy -o <scratch-file>.out <scratch-file>; echo "exit=$?"
     ```
     If the exit status is non-zero (perltidy exits 2 on a syntax error), leave
     that block unchanged, tell the user, and move on to the next block.
   - **Re-indent:** read `<scratch-file>.out` and add the block's original indent
     back to every non-blank line, so the block stays valid POD verbatim text
     with unchanged indentation.
   - **Confirm:** if the result differs from the original block, show both to
     the user and ask for confirmation. If confirmed, replace the block in the
     article with the Edit tool. Include enough surrounding lines in
     `old_string` to make it unique, since an article can repeat a block.
3. Once, after the last block (including when blocks were skipped or errored, or
   the step stopped early): `rm -f <scratch-file> <scratch-file>.out`.

## Step 5: Summary and Next Steps

Once Steps 3 to 4a are done:

1. Show summary. X, Y and Z count Step 3 issues only; issues left unreviewed after
   **Skip remaining** count in X only, and **Modify** results count as applied.
   - Total issues found: X
   - Changes applied: Y
   - Changes rejected: Z
   - Code blocks reformatted by perltidy: N (blocks the user confirmed and you
     replaced; blocks that were unchanged, errored or declined don't count)
   - Files in the PR that weren't reviewed (other `.pod` files, images, etc.),
     if any

2. Test the article:
   ```bash
   perl t/article_pod.t {article_file}
   ```

3. If there are changes, show the diff:
   ```bash
   git diff
   ```

4. Offer to commit and push:
   - **Commit and push to author's branch** - Commits changes and pushes directly to the PR author's branch (no new PR needed)
   - **Commit only** - Commits but doesn't push (user can push later)
   - **Show diff again** - Review changes once more
   - **Continue editing** - Make additional manual changes
   - **Discard changes** - Don't commit anything

5. If user chooses to commit and push:
   a. Stage and commit changes with descriptive message following repo conventions:
      ```bash
      git add {article_file}
      git commit -m "Editorial review: fix grammar and POD formatting

      - Fixed spelling/grammar issues
      - Corrected POD formatting
      - [Other specific changes]
      "
      ```
   b. Check if the PR is from a fork by examining the author:
      ```bash
      gh pr view {pr_number} --json author,headRefName --jq '{author: .author.login, branch: .headRefName}'
      ```
   c. If the PR is from a fork (author is different from repo owner):
      - Add the author's fork as a remote using SSH:
        ```bash
        git remote add {author} git@github.com:{author}/Perl-Advent.git
        ```
      - Push to the author's fork:
        ```bash
        git push {author} {current_branch}:{head_branch}
        ```
      - Example: `git push fleetfootmike fleetfootmike/main:main`
   d. If the PR is from the same repo (not a fork):
      - Push directly:
        ```bash
        git push
        ```
   e. Confirm the PR has been updated with the commit

## Important Guidelines

- **Preserve author's voice**: Only fix clear errors, don't rewrite their style
- **Light touch editing**: Per EDITING.md, maintain individuality of articles
- **Respect non-native speakers**: Fix grammar but preserve their unique voice
- **Festive elements are encouraged but optional**: Keep the author's festive
  touches, and don't add or remove any
- **Be interactive**: Always ask before applying changes
- **Technical accuracy is critical**: Flag code or claims that look wrong
- **Complex edits**: Use GitHub PR suggestions to explain them to the author
- **Test after changes**: Always run the POD test to ensure validity

Begin the workflow now with PR #{pr_number}.
