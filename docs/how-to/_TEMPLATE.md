---
# Copy this file to docs/how-to/<slug>.md and fill in every field.
# The slug is the file name without .md: lowercase words joined by dashes.
slug: plan-a-shift-schedule
# The task, as the reader would say it. Start with a verb.
title: Plan a shift schedule
# Who does this: coordinator, lead, admin, volunteer, group-leader, or contributor.
audience: coordinator
# The module this feature belongs to, in lowercase (one word or words joined by dashes).
module: scheduling
# The task card IDs this article documents.
cards:
    - SCH-001
# Slugs of articles to finish first. Use [] if there are none.
prerequisites: []
# The slug of the article to read next, or "index" for the list of all articles.
next: index
# Every org screen a step opens, as a path after the org address.
# Each step's "Open this screen" link must use one of these, written as {{org}}<path>.
deep_links:
    - /app/c__PW_Console#/shifts/new
---

# Plan a shift schedule

<!--
Rules (the lint checks all of them: npm run docs:lint):
- Plain words, grade 6 or lower. Short sentences. Say "you". Name buttons the way the screen does.
- Every step: one sentence that says what to do, an optional code block, a screenshot, and an "Open this screen" link.
- Screenshot paths are images/<slug>/step-NN.png, two digits. The journey run makes them. Never edit them by hand.
- Alt text starts with "Step N:" and says what the screen shows, so a screen reader user gets the same help.
- Pictures leave out the Salesforce header and app bar (the crop rule). When a step's action happens there, such as
  searching at the top of Salesforce, the picture shows the result of the step instead, and the alt text says what
  the reader sees once it is done. The lint checks the alt text, never that the picture shows the action.
- Links that start with {{org}} open that exact screen in the reader's own org. Use {{repo}} for files in the code.
- Delete this comment block in your copy.
-->

## Why you'd do this

Say what the reader gets in one or two short sentences. Say who it helps.

## Before you start

- You need the Portwood Coordinator permission set group.
- Read [the article to finish first](other-article.md) if this task needs one.

## Steps

### Step 1: Open the shift wizard

Click **New Shift Schedule** on the Console home page.

![Step 1: The Console home page with the New Shift Schedule button outlined.](images/plan-a-shift-schedule/step-01.png)

**Open this screen:** [New shift schedule]({{org}}/app/c__PW_Console#/shifts/new)

### Step 2: Pick the program

Choose the program these shifts belong to and click **Next**.

![Step 2: The wizard asks which program the shifts are for.](images/plan-a-shift-schedule/step-02.png)

**Open this screen:** [New shift schedule]({{org}}/app/c__PW_Console#/shifts/new)

## What's next

[See all how-to articles](README.md)
