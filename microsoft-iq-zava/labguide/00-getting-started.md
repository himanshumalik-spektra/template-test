# Build Context-Aware Agents with Microsoft IQ

**Overall estimated duration: 3 Hours**

## Overview

An AI agent is only as useful as the information it can reach. **Microsoft IQ** gives agents four kinds of context: your work data, your business data, your documents and the public web.

In this hands-on lab, you work for **Zava Retail**, a fictional company with 12 stores. You will build one agent for each kind of context. You will then bring them together in one agent that helps you handle a freezer incident at Store 104.

## Objective

By the end of this lab, you will be able to:

- **Use work context:** build a meeting-prep agent that uses email, meetings and files through Work IQ.
- **Use business context:** build a store operations agent that uses a Fabric ontology through Fabric IQ.
- **Use policy context:** build a compliance agent that answers from company policies through Foundry IQ.
- **Use web context:** build a market watch agent that checks recalls and supplier news through Web IQ.
- **Combine the context:** handle one store incident from start to finish with a single agent.

## Prerequisites

You should know the basics of Microsoft Azure and Microsoft 365, and what an AI agent is. You do not need to write code.

## Explanation of Components

- **Work IQ:** the part of Microsoft 365 Copilot that understands your emails, meetings, chats and files.
- **Fabric IQ:** business data in Microsoft Fabric, described in business terms by an **ontology**, such as stores, products and freezers.
- **Foundry IQ:** knowledge bases that let agents find and cite passages from company documents. It runs on **Foundry IQ (Azure AI Search)**, the new name for Azure AI Search.
- **Web IQ:** current information from the public web. In this lab, you use it through the **Web search** tool in Microsoft Foundry.
- **Microsoft Foundry:** the place where you build and test the agents in Labs 02 to 05.

## Agenda

| Lab | What you build | Time |
| --- | --- | --- |
| Lab 01 | Work IQ meeting-prep agent | 35 min |
| Lab 02 | Fabric IQ store operations agent | 40 min |
| Lab 03 | Foundry IQ compliance agent | 25 min |
| Lab 04 | Web IQ market watch agent | 20 min |
| Lab 05 | Microsoft IQ agent for a store incident | 30 min |

> **Note:** The other 30 minutes are for the introduction, short discussions and questions.

## Getting Started with the Lab

### Accessing Your Lab Environment

Your virtual machine and this guide open in your browser. All lab files are on the virtual machine in `C:\LabFiles`.

### Exploring Your Lab Resources

Open the **Environment** tab to see your credentials and resource names. You will use these values:

| Value | Your value | Used in |
| --- | --- | --- |
| Fabric capacity | <inject key="FabricCapacityName" enableCopy="true"/> | Lab 02 |
| Foundry project | <inject key="FoundryProjectName" enableCopy="true"/> | Labs 02 to 05 |
| Search service | <inject key="SearchServiceName" enableCopy="true"/> | Lab 03 |
| Storage account | <inject key="StorageAccountName" enableCopy="true"/> | Lab 03 |
| Deployment ID | <inject key="DeploymentID" enableCopy="false"/> | Lab 02 |

### Signing In

1. On the virtual machine, open **Microsoft Edge** and go to the following URL:

   ```
   https://portal.azure.com
   ```

2. Sign in with the following credentials if you are asked:

   - **Email/Username:** <inject key="AzureAdUserEmail" enableCopy="true"/>
   - **Temporary Access Pass:** <inject key="AzureAdUserPassword" enableCopy="true"/>

3. If you see **Stay signed in?**, select **No**.

4. If you see a welcome tour, close it. The Azure portal home page opens.

   ![Screenshot of the Azure portal home page.](./media/GS1.png)

   > **Note:** Use only this lab account. Do not sign in with your work or personal account.

### Rules for This Lab

- All stores, people, products and suppliers are fictional. Do not add real company or personal data.
- AI answers vary. Your wording will differ from the screenshots, but the facts should match.
- Dates, times and resource numbers in the screenshots will differ from yours.
- Some features are in preview, so names and screens can change.

You are ready to start. Click **Next** at the bottom of the page to go to Lab 01.
