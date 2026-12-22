---
name: coderabbit-pr-replies
description: After fixing CodeRabbit review comments on a GitHub PR, reply to every thread with its fix status and commit, and report back. Use whenever CodeRabbit comments are addressed on a PR.
---

# Reply to every CodeRabbit thread after fixing it

Fixing a CodeRabbit comment is not finished until the thread has a reply.
Always do both:

1. **Reply on each thread.** Post one reply per CodeRabbit inline comment
   that says what happened:
   - `Fixed in <short-sha>: <what changed in one or two sentences>.`
   - `Skipped: <one-line reason>.` (only when the comment was not valid or
     the fix is deferred; say what remains)
   - `No change needed: <reason>.`
   Put any caveat the fix leaves in the same reply.
2. **Report back.** In the final message, list each thread's ID, its status,
   and the commit. Say which threads are still open and why.

## How to post a reply

Use the review-comment reply endpoint, one call per thread:

```bash
gh api -X POST repos/OWNER/REPO/pulls/PR/comments/COMMENT_ID/replies \
  -f body="Fixed in abc1234: ..."
```

Only reply to top-level threads (`in_reply_to_id == null`). Check the list of
threads first, and confirm each reply's `in_reply_to_id` matches its
comment after posting.

## Rules

- Reply to each thread once. Before posting, check that no reply from you
  already exists for that comment ID.
- Map every reply to a comment ID you fetched. Do not write replies from
  memory.
- Name the commit that contains the fix, not "the latest push".
- If GitHub returns a 422 with "abuse" or a rate-limit message, stop, wait,
  then retry only the threads that failed.
- Replies are public. Get the user's go-ahead before the first batch, unless
  the user already asked for them.
- Do not resolve threads yourself. Leave resolution to the reviewer or to
  CodeRabbit's re-review.
