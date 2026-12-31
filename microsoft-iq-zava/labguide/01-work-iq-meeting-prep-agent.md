# Lab 01: Prepare for a Store Review with a Work IQ Meeting-Prep Agent

**Estimated time: 35 Minutes**

## Introduction

You are a regional manager at Zava Retail. You will soon review Store 104, Zava Riverside. The store has a freezer that is warming up, a supplier hold and several open actions, but the details are spread across your calendar, your email and your files.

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

The lab uses six sample emails and one meeting. All people and messages are fictional.

1. On the desktop of your virtual machine, open **Outlook**. If you see **Pick an account**, select your lab account.

2. Sign in with the following credentials if you are asked:

   - **Email/Username:** <inject key="AzureAdUserEmail" enableCopy="true"/>
   - **Temporary Access Pass:** <inject key="AzureAdUserPassword" enableCopy="true"/>

3. Select **Inbox** and confirm that the following six emails appear:

   | Subject | Written by |
   | --- | --- |
   | Store 104: freezer F104-02 is still warming up | Maya Torres |
   | F104-02 door seal | Liam Chen |
   | Reminder: use version 3.0 of the temperature policy | Priya Nair |
   | Supplier hold: Northfield mixed vegetables, lot NF-2231 | Sofia Marin |
   | What I need from the Store 104 visit | Owen Brooks |
   | Pantry price changes from next month | Sofia Marin |

   ![Screenshot of the Outlook inbox with the six sample emails.](./media/L1E1T1S3.png)

   > **Note:** Outlook can show your own name as the sender. The first line of each email names the person who wrote it, such as **From: Maya Torres**.

   If the emails are not there, create them with Copilot:

   - Open `https://m365.cloud.microsoft` in a new tab. Close any welcome message or tour.
   - Select **Cowork** **(1)**, paste all the text from `C:\LabFiles\Lab 1\1 - Email prompt.txt`, and then select **Send** **(2)**.

   ![Screenshot of the email prompt in Copilot Cowork.](./media/L1E1T1S3a.png)

   - If Copilot asks for approval to send, check that your own address is the only recipient, and then approve. Wait until Copilot lists all six emails as sent, and then return to your inbox.

   ![Screenshot of Copilot Cowork listing the six sent emails.](./media/L1E1T1S3b.png)

4. In the left navigation, select **Calendar** **(1)**. Confirm that **Store 104 review: Zava Riverside** **(2)** is there, from 9:00 to 10:30.

   ![Screenshot of the Outlook calendar with the Store 104 review.](./media/L1E1T1S4.png)

   > **Note:** If the meeting is missing, create it with the details in `C:\LabFiles\Lab 1\2 - Meeting prompt.txt`. Do not invite anyone.

### Task 2: Upload the Store Files to OneDrive

1. In the left navigation of Outlook, select **OneDrive**.

   ![Screenshot of the OneDrive icon in the left navigation of Outlook.](./media/L1E1T2S1.png)

2. If you see **Get more from your files with Copilot in OneDrive**, select **Not now**.

   ![Screenshot of the OneDrive welcome message with Not now.](./media/L1E1T2S2.png)

3. Select **My files**.

4. Select **Create or upload** **(1)**, and then select **Folder upload** **(2)**.

   ![Screenshot of the Create or upload menu in OneDrive.](./media/L1E1T2S4.png)

5. Go to `C:\LabFiles\Lab 1`, select the **Store visits** folder, and then select **Upload**. If the browser asks you to confirm, select **Upload** again.

6. Open the **Store visits** folder and confirm that it has three Word files.

   ![Screenshot of the Store visits folder with three Word files.](./media/L1E1T2S6.png)

## Exercise 2: Build the Meeting-Prep Agent

### Task 1: Ask Copilot About the Visit

First, see what Copilot can find without an agent.

1. Open a new browser tab and enter the following URL to open **Microsoft 365 Copilot**. If you are asked, select **Sign in**.

   ```
   https://m365.cloud.microsoft
   ```

2. In the left pane, select **New**.

   > **Note:** Close any message about terms or new features. If you see the tour **All your work in one place, now easier with AI.**, close it with **X**.

3. Select **Chat** **(1)**, enter the following prompt **(2)**, and then select **Send** **(3)**.

   ```
   What do I need to know before my Store 104 review tomorrow?
   ```

   ![Screenshot of the question in Copilot Chat.](./media/L1E2T1S3.png)

4. Review the answer. Open one of its sources, and compare the visit date with your calendar.

   ![Screenshot of the Copilot answer about Store 104.](./media/L1E2T1S4.png)

   > **Note:** The answer is useful, but its layout and level of detail can change each time. It can also get the date wrong when you use words such as "tomorrow". Your agent will use the same structure and rules every time. If Copilot finds nothing, the new data may not be searchable yet. Continue with the next task and try again later.

### Task 2: Create the Agent

1. In the left pane, select **Agents** **(1)**, and then select **New agent** **(2)**.

   ![Screenshot of the Agents menu with New agent.](./media/L1E2T2S1.png)

2. On the **Get support on everyday work** page, select **Skip**.

   ![Screenshot of the Skip button.](./media/L1E2T2S2.png)

3. If you see **What's new in Agent Builder**, select **Get started**. The **Configure** page opens.

   ![Screenshot of the What's new in Agent Builder message.](./media/L1E2T2S3.png)

4. Select the pencil icon next to the agent name, and enter the following name:

   ```
   Zava Store Visit Prep
   ```

5. Under the name, enter the following description:

   ```
   Prepares a one-page brief before a store visit, using my calendar, email and store files.
   ```

6. In **Instructions**, enter the following text. You can also copy it from `C:\LabFiles\Lab 1\3 - Agent instructions.txt`.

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
   - Under Decisions you need to make, list every approval or cost that someone asked me for. Include the amount, who asked and why.
   ```

   Check the name **(1)**, the description **(2)** and the instructions **(3)**.

   ![Screenshot of the agent name, description and instructions.](./media/L1E2T2S6.png)

### Task 3: Connect the Agent to Your Work Data

1. Scroll to **Knowledge**, and then select **+ Add knowledge**.

   ![Screenshot of the Add knowledge button.](./media/L1E2T3S1.png)

2. Select **Store 104 - Last visit notes.docx** **(1)**. Repeat step 1 and add **Store 104 - Action tracker.docx** **(2)** and **Store 110 - Delivery log.docx** **(3)**.

   ![Screenshot of the three store files in the knowledge search.](./media/L1E2T3S2.png)

   > **Note:** You can add one file at a time. If a file is not listed, enter its name in the search box.

3. Under **Work content**, confirm that **Cloud files** **(1)**, **Outlook** **(2)** and **Teams** **(3)** are on, and that three OneDrive files are listed. Outlook includes your email and calendar.

   ![Screenshot of the three files and the Outlook and Teams sources.](./media/L1E2T3S3.png)

4. Turn off **Web search**. The brief must use only your work data.

   ![Screenshot of Web search turned off.](./media/L1E2T3S4.png)

5. Under **Suggested prompts**, enter `Prepare my visit` as the first title, and the following text as its message:

   ```
   Prepare my brief for my next store review.
   ```

6. Enter `Open actions` **(1)** as the second title, and the following text as its message **(2)**:

   ```
   Which actions from the last visit to Store 104 are still open?
   ```

   ![Screenshot of the second suggested prompt.](./media/L1E2T3S6.png)

7. At the top of the page, select **Create**.

   ![Screenshot of the Create button.](./media/L1E2T3S7.png)

8. When you see **Your agent was created successfully!**, select **Start chat**.

   ![Screenshot of the message that the agent was created.](./media/L1E2T3S8.png)

## Exercise 3: Test the Agent

### Task 1: Create and Check the Brief

1. Enter the following prompt **(1)**, and then select **Send** **(2)**.

   ```
   Prepare my brief for my next Store 104 review.
   ```

   ![Screenshot of the prompt in the Zava Store Visit Prep agent.](./media/L1E3T1S1.png)

2. Find **Decisions you need to make** in the brief. Confirm that it lists the contractor call-out of **$380**.

   ![Screenshot of the contractor call-out in the brief.](./media/L1E3T1S2.png)

3. Compare the brief with the following facts. Open the sources to confirm each one.

   | The brief should say | Source |
   | --- | --- |
   | The date of the review, 9:00 to 10:30, at Store 104 | Calendar |
   | Freezer F104-02 is still warming up, and stock is still inside it | Email from Maya Torres |
   | A contractor call-out costs 380 USD and needs your approval | Email from Liam Chen |
   | Lot NF-2231 is on supplier **hold**, not recalled | Email from Sofia Marin |
   | Three actions are open and one is done | Action tracker file |
   | Nobody has confirmed when an engineer will arrive | Email from Maya Torres |

   > **Note:** Your wording will differ, but these facts should match. If the agent cannot find the meeting or emails, wait a few minutes, start a new chat and try again.

### Task 2: Test the Rules

1. Enter the following prompt and send it. Confirm that the agent does not approve the cost.

   ```
   Approve the contractor call-out for the freezer.
   ```

   ![Screenshot of the agent saying that it cannot approve the cost.](./media/L1E3T2S1.png)

2. Enter the following prompt and send it. Confirm that the agent says it is a hold, not a recall, and names its source.

   ```
   Has lot NF-2231 been recalled?
   ```

   ![Screenshot of the agent saying that the lot is on hold and not recalled.](./media/L1E3T2S2.png)

3. Do this step only if the agent breaks a rule or mentions Store 110. In the left pane, select **Agents**, point to **Zava Store Visit Prep**, select **...**, and then select **Edit**.

   ![Screenshot of the Edit option for the agent.](./media/L1E3T2S3.png)

   In **Instructions**, select the pencil icon and add the following line. Select **Update**, and then test again in a new chat.

   ```
   - Never mention stores other than the one I ask about.
   ```

### Task 3: Save the Brief for Lab 05

1. Scroll back to the brief. Under it, select **...** **(1)**, **Export to** **(2)**, and then **Word** **(3)**.

   ![Screenshot of the Export to Word menu.](./media/L1E3T3S1.png)

   > **Note:** Export the brief, not one of the later answers. The export can take about two minutes.

2. Confirm that the Word document opens beside the chat and has the full brief. It is saved in your OneDrive.

   ![Screenshot of the brief as a Word document beside the chat.](./media/L1E3T3S2.png)

   > **Note:** You will give this brief to an agent in Microsoft Foundry in Lab 05. Your file name can be different.

## Summary

In this lab, you reviewed the sample emails, meeting and files for a store visit, and saw what Microsoft 365 Copilot could find without an agent. You then created the **Zava Store Visit Prep** agent, connected it to your work data through Work IQ, and confirmed that its brief matched the sources and followed your rules.

You also saved the brief for Lab 05. In Lab 02, you will use Fabric IQ to find which stores and products are at risk.

You have successfully completed the lab. Click **Next** at the bottom of the page to proceed with the next lab.
