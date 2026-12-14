---
slug: connect-a-background-check-or-payment-provider
title: "Connect a background check or payment provider"
audience: admin
module: provider-slots
cards:
    - PRV-005
prerequisites: []
next: index
deep_links:
    - /app/c__PW_Console#/provider-slots
    - /app/c__PW_Console#/provider-slots/setup
---

# Connect a background check or payment provider

## Why you'd do this

A provider does work for you, like a background check or a payment. Portwood sends the work as an event, and the provider answers. Portwood never calls out on its own.

## Before you start

- You need the Portwood Admin permission set group.
- If a Flow or an Apex class does the work, have its name ready.

## Steps

### Step 1: Open Providers

Click Setup, then Providers.

![Step 1: The Providers page lists each slot, who does its work, and if it is ready.](images/connect-a-background-check-or-payment-provider/step-01.png)

**Open this screen:** [Providers]({{org}}/app/c__PW_Console#/provider-slots)

### Step 2: Pick the slot

Click **Set up** on a slot, or pick the slot in the wizard and click **Next**.

![Step 2: The wizard asks which slot you are setting up.](images/connect-a-background-check-or-payment-provider/step-02.png)

**Open this screen:** [Add a provider]({{org}}/app/c__PW_Console#/provider-slots/setup)

### Step 3: Pick who does the work

Pick Manual, Demo, Flow, Apex class, or Event only, and click **Next**.

![Step 3: The wizard asks who does the work, with a hint under each choice.](images/connect-a-background-check-or-payment-provider/step-03.png)

**Open this screen:** [Add a provider]({{org}}/app/c__PW_Console#/provider-slots/setup)

### Step 4: Type the Flow or class name

For a Flow or an Apex class, type its name and click **Next**.

> Tip: Portwood checks that the Flow is on or the class is there when you save.

![Step 4: The wizard asks what the Flow or Apex class is called.](images/connect-a-background-check-or-payment-provider/step-04.png)

**Open this screen:** [Add a provider]({{org}}/app/c__PW_Console#/provider-slots/setup)

### Step 5: Add the Give link

For donations, type the web address where people give, or leave it blank, and click **Next**.

> Tip: The address must start with https://.

![Step 5: The wizard asks where people give.](images/connect-a-background-check-or-payment-provider/step-05.png)

**Open this screen:** [Add a provider]({{org}}/app/c__PW_Console#/provider-slots/setup)

### Step 6: Check and save

Read your answers and click **Publish**.

> Tip: It can take a minute for the new provider to show on the list.

![Step 6: The check step lists the slot and who does the work.](images/connect-a-background-check-or-payment-provider/step-06.png)

**Open this screen:** [Add a provider]({{org}}/app/c__PW_Console#/provider-slots/setup)

### Step 7: Send a test

Click **Send a test** on the slot to see that the provider answers.

> Tip: Last test shows the time you sent it until you leave the page.

![Step 7: The Providers page says the test request went to the slot and shows when it was sent.](images/connect-a-background-check-or-payment-provider/step-07.png)

**Open this screen:** [Providers]({{org}}/app/c__PW_Console#/provider-slots)

## What's next

[See all how-to articles](README.md)
