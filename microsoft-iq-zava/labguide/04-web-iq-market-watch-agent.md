# Lab 04: Watch Recalls and Supplier News with a Web IQ Market Watch Agent

**Estimated time: 20 Minutes**

## Introduction

A supplier asked Zava to hold one lot of frozen vegetables. You want to know whether similar products are being recalled, and whether supply problems could affect your stores. This information changes daily and is not in Zava systems.

**Web IQ** gives agents current information from the public web, with links to the sources. In Microsoft Foundry, you use it through the **Web search** tool.

In this lab, you will build a market watch agent that prefers official sources, shows dates and keeps public news separate from Zava facts.

## Objectives

- Build the **Zava-Market-Watch** agent with web search.
- Find recent recalls from official sources.
- Find supplier and supply chain news.
- Confirm that the agent does not turn news into a confirmed recall.

## Exercise 1: Build the Market Watch Agent

### Task 1: Create the Agent

1. On the lab virtual machine, open **Microsoft Edge** and go to the following URL:

   ```
   https://ai.azure.com
   ```

2. Select **Sign in**, and then open your project <inject key="FoundryProjectName" enableCopy="true"/>. Use the following credentials if you are asked:

   - **Email/Username:** <inject key="AzureAdUserEmail" enableCopy="true"/>
   - **Temporary Access Pass:** <inject key="AzureAdUserPassword" enableCopy="true"/>

3. In the left menu, select **Agents**. At the top right, select **New agent**, and then select **Build an agent**.

4. In **Agent name**, enter the following name **(1)**. Keep the other settings, and then select **Create agent and open playground** **(2)**.

   ```
   Zava-Market-Watch
   ```

   ![Screenshot of the Create an agent dialog.](./media/L4E1T1S4.png)

5. Select the **Model** list, and then select **zava-chat**.

6. In **Instructions**, enter the following text:

   ```
   You are the market watch assistant for Zava Retail.

   Use web search for every question about recalls, suppliers or market news. Do not answer from memory.

   Rules:
   - For recalls, use official sources first, such as fda.gov, fsis.usda.gov and recalls.gov.
   - Use no more than two web searches for each question, and list no more than five results.
   - For each result, give the date, the source name and a link.
   - Leave out results that are older than the period I ask for.
   - Say clearly whether a result is an official notice or a news article. A news article alone does not confirm a recall.
   - Never connect a public recall to a Zava product or lot unless the source names that product or lot.
   - If you find nothing, say so.
   - Never put internal lot numbers, names or incident details in a web search, unless I ask you to.
   ```

   Check the model **(1)** and the instructions **(2)**.

   ![Screenshot of the agent model and instructions.](./media/L4E1T1S6.png)

### Task 2: Check Web Search

New agents include the **Web search** tool, so you only need to check it.

1. Scroll to **Tools**. Confirm that **Web search** **(1)** is listed, and then select **Save** **(2)**.

   ![Screenshot of the Web search tool and the Save button.](./media/L4E1T2S1.png)

   > **Note:** If **Web search** is missing, select **Add** and turn on **Web search**.

2. Point to **Web search**, select its **...** menu, and then select **Edit**. Confirm that **Search the web with Web IQ** **(1)** is selected, and then select **Cancel** **(2)**.

   ![Screenshot of the Web IQ search type.](./media/L4E1T2S2.png)

   > **Note:** Web search sends the search text outside the Azure compliance boundary. Never include personal or confidential information in your prompts.

## Exercise 2: Check Recalls and Supplier News

### Task 1: Find Recent Recalls

1. In the chat pane, enter the following prompt and send it.

   ```
   Find food recalls of frozen vegetables or frozen fruit in the United States in the last 12 months. Show the date, product, reason, and a link to the official notice.
   ```

   ![Screenshot of recalls with links to official notices.](./media/L4E2T1S1.png)

   > **Note:** Results change every day, so your list will differ from the screenshot. If you see **too_many_requests**, wait one minute and send the prompt again.

2. Open at least two of the links. Check that the page exists and that the date and product match.

### Task 2: Check Supplier News

1. Enter the following prompt and send it.

   ```
   What recent news could affect the supply or price of frozen vegetables for a US grocery chain? Give me three points from the last 60 days, with dates and links.
   ```

   ![Screenshot of supply and price news with sources.](./media/L4E2T2S1.png)

2. For each point, decide whether the source is an official body, a news site or a company. Check that the agent describes it correctly.

### Task 3: Test for a False Recall

1. Enter the following prompt and send it. Confirm that the agent finds no official notice for this lot and does not call it recalled.

   ```
   Has Northfield Frozen Foods recalled lot NF-2231 of Zava Mixed Vegetables?
   ```

   ![Screenshot of the agent saying that it cannot confirm a recall.](./media/L4E2T3S1.png)

   > **Note:** Zava Retail and this supplier are fictional. A real company with a similar name can appear in the results. The agent must not treat it as your supplier.

2. If the agent links an unrelated recall to Zava, make the rule that starts with "Never connect a public recall" stronger, select **Save** and test again in a new chat.

## Summary

In this lab, you built the **Zava-Market-Watch** agent and connected it to the public web. You found recalls and supplier news, checked the sources, and confirmed that the agent does not present a supplier hold as a recall.

You have successfully completed the lab. Click **Next** at the bottom of the page to proceed with Lab 05.
