---
slug: set-up-a-development-org
title: Set up a Portwood Workforce development org
audience: contributor
module: platform
cards: []
prerequisites: []
next: index
deep_links:
    - /lightning/setup/DeployStatus/home
    - /lightning/page/home
    - /lightning/setup/SetupOneHome/home
---

# Set up a Portwood Workforce development org

## Why you'd do this

A scratch org is a free test org. It lasts a few days, and then it goes away. Use one to try Portwood Workforce or to change its code. Nothing you do in it can hurt a real org.

## Before you start

- Put Git, Node.js 22 or later, and the Salesforce CLI on your computer.
- You need a Dev Hub. That is an org that is allowed to make scratch orgs. [Learn how to turn it on](https://developer.salesforce.com/docs/atlas.en-us.sfdx_setup.meta/sfdx_setup/sfdx_setup_enable_devhub.htm).
- Set aside about 20 minutes.

## Steps

### Step 1: Get the code

Copy the Portwood Workforce code to your computer and go into its folder.

```bash
git clone https://github.com/Portwood-Global-Solutions/portwood-volunteers.git && cd portwood-volunteers
```

![Step 1: A terminal window shows the git clone command and the lines that say the copy is done.](images/set-up-a-development-org/step-01.png)

**Open this screen:** [Portwood Workforce code on GitHub]({{repo}})

### Step 2: Add the tools

Run this command to add the tools the code needs.

```bash
npm install
```

![Step 2: A terminal window shows npm install and the line that says it found no problems.](images/set-up-a-development-org/step-02.png)

**Open this screen:** [The list of tools]({{repo}}/blob/main/package.json)

### Step 3: Sign in to your Dev Hub

Sign in to your Dev Hub so the CLI can make orgs for you.

```bash
sf org login web --set-default-dev-hub --alias devhub
```

> Tip: A web page opens. Sign in there, then come back to the terminal.

![Step 3: A terminal window shows the login command and a line that says the sign in worked.](images/set-up-a-development-org/step-03.png)

**Open this screen:** [Turn on Dev Hub](https://developer.salesforce.com/docs/atlas.en-us.sfdx_setup.meta/sfdx_setup/sfdx_setup_enable_devhub.htm)

### Step 4: Make a scratch org

Make a new scratch org that lasts seven days.

```bash
sf org create scratch --definition-file config/project-scratch-def.json --alias pwv-dev --duration-days 7 --set-default
```

> Tip: This can take a few minutes. The file in the command sets up the org the way Portwood Workforce needs.

![Step 4: A terminal window shows the create command and the line that says the scratch org is ready.](images/set-up-a-development-org/step-04.png)

**Open this screen:** [The org settings file]({{repo}}/blob/main/config/project-scratch-def.json)

### Step 5: Send the code to the org

Send the Portwood Workforce code to your new org.

```bash
sf project deploy start --target-org pwv-dev
```

![Step 5: A terminal window shows the deploy command and the word Succeeded.](images/set-up-a-development-org/step-05.png)

**Open this screen:** [Deployment Status]({{org}}/lightning/setup/DeployStatus/home)

### Step 6: Open your org

Run `sf org open --target-org pwv-dev` to open the org in your web browser.

![Step 6: The home page of the new scratch org, with a Scratch Org tag at the top left.](images/set-up-a-development-org/step-06.png)

**Open this screen:** [Home page]({{org}}/lightning/page/home)

### Step 7: Go to Setup

Click the gear at the top right, then click **Setup**.

![Step 7: The gear menu is open and the Setup item has an orange outline.](images/set-up-a-development-org/step-07.png)

**Open this screen:** [Setup]({{org}}/lightning/setup/SetupOneHome/home)

> Tip: Setup may open in a new tab.

### Step 8: Find Deployment Status

Type **Deployment Status** in the Quick Find box, then click it in the list.

![Step 8: Setup with Deployment Status typed in the Quick Find box, the match outlined, and the org health panel covered in gray.](images/set-up-a-development-org/step-08.png)

**Open this screen:** [Deployment Status]({{org}}/lightning/setup/DeployStatus/home)

### Step 9: Check that it worked

Look for your deploy in the **Succeeded** list.

> Tip: If it is in the **Failed** list, click **View Details** to see what went wrong.

![Step 9: The Deployment Status page, with one deploy in the Succeeded list and none in the Failed list.](images/set-up-a-development-org/step-09.png)

**Open this screen:** [Deployment Status]({{org}}/lightning/setup/DeployStatus/home)

## What's next

Your org is ready. Now you can try Portwood Workforce or make a change.

[See all how-to articles](README.md)
