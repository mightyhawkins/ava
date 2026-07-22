---
title: Markdown pitfalls
tags: [meta/formatting]
---
# Heading one

Not a tag: the URL https://example.com/docs#installation carries a fragment.

```bash
# this comment is not a tag
git commit -m "#123 fix parser"
```

Inline `#hashtag-in-code` should also be ignored. Only #meta/real-tag counts.
