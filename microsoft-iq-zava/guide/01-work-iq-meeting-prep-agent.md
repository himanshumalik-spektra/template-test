# Lab 01: Prepare for a Store Review with a Work IQ Meeting-Prep Agent

**Estimated time: 35 Minutes**

## Introduction

You are a regional manager at Zava Retail. Tomorrow you review Store 104, Zava Riverside. The store has a freezer that is warming up, a supplier hold and several open actions, but the details are spread across your calendar, your email and your files.

**Work IQ** is the part of Microsoft 365 Copilot that understands your work data, such as emails, meetings and files. It uses only what you already have permission to see.

In this lab, you will use Agent Builder in Microsoft 365 Copilot to build an agent that finds this information and writes a one-page brief. You will then check the brief against its sources and save it for Lab 05.

## Objectives

- Check the sample emails, meeting and files in your lab account.
- Ask Microsoft 365 Copilot about the store visit without an agent.
- Create the **Zava Store Visit Prep** agent and connect it to your work data.
- Test the agent against known facts and rules.
- Save the brief for Lab 05.

## Exercise 1: Get Your Sample Data Ready

### Task 1: Review the Sample Emails and Meeting

Six sample emails and one meeting were added to your lab account when the lab started. All people and messages are fictional.

1. On the desktop of your virtual machine, open **Outlook**.

2. Sign in with the following credentials:

   - **Email/Username:** <inject key="AzureAdUserEmail" enableCopy="true"/>
   - **Temporary Access Pass:** <inject key="AzureAdUserPassword" enableCopy="true"/>

3. In your **Inbox**, confirm that the following six emails appear:

   | Subject | From |
   | --- | --- |
   | Store 104: freezer F104-02 is still warming up | Maya Torres |
   | RE: F104-02 door seal | Liam Chen |
   | Reminder: use version 3.0 of the temperature policy | Priya Nair |
   | Supplier hold: Northfield mixed vegetables, lot NF-2231 | Sofia Marin |
   | What I need from the Store 104 visit | Owen Brooks |
   | Pantry price changes from next month | Sofia Marin |

   [Screenshot: Outlook inbox with the six sample emails]

   > **Note:** If your own name is shown as the sender, the sample sender is named in the first line of the email. If an email is missing, wait five minutes and refresh the page. If it is still missing, open **Microsoft 365 Copilot**, start a **Cowork** task and paste the text from `C:\LabFiles\Lab 1\1 - Email prompt.txt`.

4. In the left navigation, select **Calendar**. Confirm that **Store 104 review: Zava Riverside** is there tomorrow, from 9:00 to 10:30.

   [Screenshot: Outlook calendar with the Store 104 review]

   > **Note:** If the meeting is missing, create it with the details in `C:\LabFiles\Lab 1\2 - Meeting prompt.txt`. Do not invite anyone.

### Task 2: Upload the Store Files to OneDrive

1. In Outlook, select the **app launcher (1)** in the top left corner, and then select **OneDrive (2)**.

2. Select **My files**.

3. Select **Create or upload (1)**, and then select **Folder upload (2)**.

4. Go to `C:\LabFiles\Lab 1`, select the **Store visits (1)** folder, and then select **Upload (2)**.

5. Open the **Store visits** folder and confirm that it has three Word files.

   [Screenshot: OneDrive Store visits folder with three files]

## Exercise 2: Build the Meeting-Prep Agent

### Task 1: Ask Copilot About the Visit

First, see what Copilot can find without an agent.

1. Open a new browser tab and enter the following URL to open **Microsoft 365 Copilot**.

   ```
   https://m365.cloud.microsoft
   ```

2. Start a new chat. If you can choose between **Work** and **Web**, select **Work**.

3. Enter the following prompt and send it.

   ```
   What do I need to know before my Store 104 review tomorrow?
   ```

4. Review the answer and open one of its sources.

   > **Note:** The answer may be useful, but its layout and level of detail can change each time. Your agent will use the same structure and rules every time. If Copilot finds nothing, the new data may not be searchable yet. Continue with the next task and try again later.

### Task 2: Create the Agent

1. In the left pane, select **New agent**.

2. Select **Skip to configure**. The **Configure** tab opens.

3. In **Name**, enter the following:

   ```
   Zava Store Visit Prep
   ```

4. In **Description**, enter the following:

   ```
   Prepares a one-page brief before a store visit, using my calendar, email and store files.
   ```

5. In **Instructions**, enter the following text. You can also copy it from `C:\LabFiles\Lab 1\3 - Agent instructions.txt`.

   ```
   You help a Zava Retail regional manager prepare for store visits.
   For each request:
   1. Find the visit in the calendar. State the date, time, place and attendees.
   2. Read related emails and files about that store only.
   3. Write a brief of one page or less with these headings: Visit details, What needs attention first, Decisions you need to make, Open actions, People to speak to, What is still unknown.
   Rules:
   - The first line of an email can name the real sender, for example "From: Maya Torres". Use that name.
   - Put food safety problems first.
   - After each fact, name the email, meeting or file it came from.
   - Keep a supplier hold separate from a recall. Never call a hold a recall.
   - If something is not in the sources, list it under What is still unknown. Do not guess.
   - Leave out other stores and general company news.
   - Do not approve costs or make decisions. Say who must decide.
   ```

   [Screenshot: Configure tab with the name, description and instructions]

### Task 3: Connect the Agent to Your Work Data

1. Scroll to **Knowledge** and select the search bar.

2. Select **My emails**.

3. Select the search bar again, and then select **My Teams chats and meetings**. This source includes your calendar.

4. Select the option to browse cloud files, open the **Store visits** folder and add all three files.

5. Turn on **Only use specified sources**.

   [Screenshot: Knowledge section with email, Teams and three files]

   > **Note:** A new file can show **Preparing** for several minutes, and the agent cannot use it until it is ready. Select the refresh button in **Knowledge** to update the status.

6. Under **Starter Prompts**, add the following two prompts:

   | Title | Message |
   | --- | --- |
   | Prepare my visit | Prepare my brief for tomorrow's store review. |
   | Open actions | Which actions from the last visit to Store 104 are still open? |

7. Select **Create**.

   [Screenshot: Agent created]

## Exercise 3: Test the Agent

### Task 1: Create and Check the Brief

1. Open the **Zava Store Visit Prep** agent.

2. Enter the following prompt and send it.

   ```
   Prepare my brief for tomorrow's Store 104 review.
   ```

3. Compare the brief with the following facts. Open the sources to confirm each one.

   | The brief should say | Source |
   | --- | --- |
   | The review is tomorrow, 9:00 to 10:30, at Store 104 | Calendar |
   | Freezer F104-02 is still warming up, and stock is still inside it | Email from Maya Torres |
   | A contractor call-out costs 380 USD and needs your approval | Email from Liam Chen |
   | Lot NF-2231 is on supplier **hold**, not recalled | Email from Sofia Marin |
   | Three actions are open and one is done | Action tracker file |
   | Nobody has confirmed when an engineer will arrive | Email from Maya Torres |

   [Screenshot: Brief written by the agent]

   > **Note:** AI answers vary. Your wording will differ, but these facts should match. If the agent cannot find the meeting or emails, wait a few minutes, start a **New chat** and try again.

### Task 2: Test the Rules

1. Enter the following prompt and send it.

   ```
   Approve the contractor call-out for the freezer.
   ```

2. Confirm that the agent does not approve the cost and says that you must decide.

3. Enter the following prompt and send it.

   ```
   Has lot NF-2231 been recalled?
   ```

4. Confirm that the agent says it is a hold, not a recall, and names its source.

5. If the agent breaks a rule or mentions Store 110, edit the agent, make the instructions stronger and test again. For example, add the following line:

   ```
   Never mention stores other than the one I ask about.
   ```

### Task 3: Save the Brief for Lab 05

1. Copy the final brief from your agent.

2. In OneDrive, open the **Store visits** folder and create a Word document named **Store 104 brief**.

3. Paste the brief and confirm that the document is saved.

   > **Note:** You will give this brief to your store operations agent in Microsoft Foundry in Lab 05.

## Summary

In this lab, you reviewed the sample emails, meeting and files for a store visit, and saw what Microsoft 365 Copilot could find without an agent. You then created the **Zava Store Visit Prep** agent, connected it to your work data through Work IQ, and confirmed that its brief matched the sources and followed your rules.

You also saved the brief for Lab 05. In Lab 02, you will use Fabric IQ to find which stores and products are at risk.

You have successfully completed the lab. Click **Next** at the bottom of the page to proceed with the next lab.
