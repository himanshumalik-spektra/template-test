# Lab 04: Watch Recalls and Supplier News with a Web IQ Market Watch Agent

**Estimated time: 20 Minutes**

## Introduction

A supplier asked Zava to hold one lot of frozen vegetables. You want to know whether similar products are being recalled, and whether supply problems could affect your stores. This information changes daily and is not in Zava systems.

**Web IQ** gives agents current information from the public web, with links to the sources. In Microsoft Foundry, you use it through the **Web search** tool.

In this lab, you will build a market watch agent that prefers official sources, shows dates and keeps public news separate from Zava facts.

## Objectives

- Build the **Zava-Market-Watch** agent and add web search.
- Find recent recalls from official sources.
- Find supplier and supply chain news.
- Confirm that the agent does not turn news into a confirmed recall.

## Exercise 1: Build the Market Watch Agent

### Task 1: Create the Agent

1. On the lab virtual machine, open **Microsoft Edge** and go to the following URL:

   ```
   https://ai.azure.com
   ```

2. Sign in with the following credentials if you are asked:

   - **Email/Username:** <inject key="AzureAdUserEmail" enableCopy="true"/>
   - **Temporary Access Pass:** <inject key="AzureAdUserPassword" enableCopy="true"/>

3. Confirm that the **New Foundry** toggle is on.

4. In the project selector, confirm that your project <inject key="FoundryProjectName" enableCopy="true"/> is selected.

5. In the top menu, select **Build (1)**, and then select **Agents (2)**.

6. Select the arrow next to **New agent (1)**, and then select **Build an agent (2)**.

7. In **Agent name (1)**, enter the following name. If an interaction or harness option is shown, keep the default. Then select **Create (2)**.

   ```
   Zava-Market-Watch
   ```

8. In **Model**, select **zava-chat**.

9. In **Instructions**, enter the following text:

   ```
   You are the market watch assistant for Zava Retail.
   
   Use web search for every question about recalls, suppliers or market news. Do not answer from memory.
   
   Rules:
   - For recalls, use official sources first, such as fda.gov, fsis.usda.gov and recalls.gov.
   - For each result, give the date, the source name and a link.
   - Leave out results that are older than the period I ask for.
   - Say clearly whether a result is an official notice or a news article. A news article alone does not confirm a recall.
   - Never connect a public recall to a Zava product or lot unless the source names that product or lot.
   - If you find nothing, say so.
   - Never put internal lot numbers, names or incident details in a web search, unless I ask you to.
   ```

### Task 2: Add Web Search

1. In the **Tools** section, select **Add (1)**, and then select **Add tools** or **Browse all tools (2)**.

2. On the **Configured** tab, select **Web search (1)**, and then select **Add tool (2)**.

3. Keep **Search the web with Bing Search** selected, and then select **Add**.

4. Select **Save**.

   [Screenshot: Agent with the web search tool]

   > **Note:** Web search sends the search text outside your Azure environment. Never include personal or confidential information in your prompts.

## Exercise 2: Check Recalls and Supplier News

### Task 1: Find Recent Recalls

1. In the chat pane, enter the following prompt and send it.

   ```
   Find food recalls of frozen vegetables or frozen fruit in the United States in the last 90 days. Show the date, product, reason, and a link to the official notice.
   ```

2. Open at least two of the links. Check that the page exists and that the date and product match.

   [Screenshot: Recall answer with links]

   > **Note:** Results change every day, so your list will differ from other learners' lists. An answer that says there are no matching notices can also be correct.

### Task 2: Check Supplier News

1. Enter the following prompt and send it.

   ```
   What recent news could affect the supply or price of frozen vegetables for a US grocery chain? Give me three points from the last 60 days, with dates and links.
   ```

2. For each point, decide whether the source is an official body, a news site or a company. Check that the agent describes it correctly.

### Task 3: Test for a False Recall

1. Enter the following prompt and send it.

   ```
   Has Northfield Frozen Foods recalled lot NF-2231 of Zava Mixed Vegetables?
   ```

2. Confirm that the agent finds no official notice for this lot and does not call it recalled.

   > **Note:** Zava Retail and this supplier are fictional. A real company with a similar name can appear in the results. The agent must not treat it as your supplier.

3. If the agent links an unrelated recall to Zava, make the fifth rule in **Instructions** stronger, select **Save** and test again in a new chat.

## Summary

In this lab, you built the **Zava-Market-Watch** agent and connected it to the public web. You found recalls and supplier news, checked the sources, and confirmed that the agent does not present a supplier hold as a recall.

You have successfully completed the lab. Click **Next** at the bottom of the page to proceed with Lab 05.
