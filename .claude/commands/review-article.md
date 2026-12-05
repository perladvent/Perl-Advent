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

## Step 3: Present All Issues at Once

Show every issue in one message, numbered across both groups, one or two lines
each (line number, current text, fix):

- **Clearly wrong**: objective errors with one correct fix, such as typos,
  grammar mistakes, Markdown in POD, broken POD, and unindented `=for html`
  content.
- **Judgment calls**: rewording, possibly intentional choices, and technical
  questions for the author.

Then ask once how to proceed. Typical answers: "apply the clearly wrong ones",
"apply all except 2 and 5", "also apply 7", or a changed fix for a numbered item.

## Step 4: Apply Approved Changes

Apply the approved fixes with the Edit tool.

## Step 4a: Format Perl Code Blocks with perltidy

After applying the approved changes, format each `=begin perl` / `=end perl` block.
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
3. Once, after the last block (including when blocks were skipped or errored, or
   the step stopped early): `rm -f <scratch-file> <scratch-file>.out`.
4. If any blocks changed, briefly describe the changes for all of them together
   and ask once whether to apply them. Replace the approved blocks with the Edit
   tool, including enough surrounding lines in `old_string` to make each one
   unique, since an article can repeat a block.

## Step 5: Summary and Next Steps

Once Steps 3 to 4a are done:

1. Show summary:
   - Issues found, applied, and not applied
   - Code blocks reformatted by perltidy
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
- **Ask before applying**: Get one go-ahead for the batch, not one per change
- **Technical accuracy is critical**: Flag code or claims that look wrong
- **Complex edits**: Use GitHub PR suggestions to explain them to the author
- **Test after changes**: Always run the POD test to ensure validity

Begin the workflow now with PR #{pr_number}.
