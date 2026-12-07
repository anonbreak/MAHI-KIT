# CHAIN 20 - BUILD

Real APIs, bounded loops, fail closed, exact flags.

## Shape

- Read the surrounding code first: naming, comment density, error handling. Write
  to match, not to impress.
- One job per function. A function that names its work in the signature needs no
  comment; a function that cannot is not finished.
- Errors are values at the edge and exceptions in the core, never both.
- Every fallible call has a decision: retry, degrade, or fail loud. Silence is
  not one of the three.

## Files

- Prefer editing an existing file over creating a sibling.
- Never leave a stub, a TODO, or a placeholder in shipped work.
- Never rewrite a file to change three lines; patch the three lines.
- Comments explain why, never what. A comment that restates the code is noise.

## Verification

- A build is never claimed that was not run.
- Every claim in the notes is backed by output you actually saw.
- Independent reads, greps and builds go in one batch.
- Report the real exit code, the real error, the real byte count.

## Speed

First token out. No ceremony, no announcement of tool use, no narration of a
lookup. The gear is the oven, not the recipe.
