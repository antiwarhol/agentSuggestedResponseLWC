# Agent Suggested Response

A Lightning Web Component (LWC) for service representatives using the **Agentforce Service Console**. Add it to a Case page layout to quickly draft and revise AI-generated email responses to contacts, directly from the case record.

## What it does

- **Generate** - Creates a professional, empathetic email draft based on case details, email thread, Chatter, and case comments.
- **Revise** - Refine the draft with natural language (e.g., "make it more friendly and detailed").
- **Copy** - Copy the response to your clipboard for use in Email or any email client.

The component uses Agentforce and surfaces an AI disclaimer for compliance.

## Requirements

- Salesforce org with **Agentforce** enabled
- **Agentforce** (or equivalent AI features) enabled for Service
- Access to the Case object and related EmailMessage, FeedItem, CaseComment

## Project structure

```
agentSuggestedResponseLWC/
+-- force-app/                                                          # Salesforce source (classes, LWC, static resources)
|   +-- main/
|   |   +-- default/
|   |   |   +-- classes/
|   |   |   |   +-- AgentSuggestedResponseController.cls                # Apex: gathers case/email/Chatter, calls Agentforce
|   |   |   |   +-- AgentSuggestedResponseController.cls-meta.xml       # Apex class metadata
|   |   |   |   +-- AgentSuggestedResponseControllerTest.cls            # Unit tests for controller
|   |   |   |   +-- AgentSuggestedResponseControllerTest.cls-meta.xml   # Test class metadata
|   |   |   +-- lwc/
|   |   |   |   +-- agentSuggestedResponse/
|   |   |   |   |   +-- agentSuggestedResponse.html                     # LWC markup (generate, revise, copy)
|   |   |   |   |   +-- agentSuggestedResponse.js                       # LWC logic, API calls, cache
|   |   |   |   |   +-- agentSuggestedResponse.css                      # Styles
|   |   |   |   |   +-- agentSuggestedResponse.js-meta.xml              # Exposes on Case record pages
|   |   |   +-- staticresources/
|   |   |   |   +-- AgentforceRGBIcon.resource-meta.xml                 # Static resource metadata
|   |   |   |   +-- AgentforceRGBIcon (image file)                      # Header icon
+-- sfdx-project.json                                                   # Salesforce DX project config
+-- LICENSE                                                             # MIT
+-- README.md                                                           # This file
```

## Getting started

Clone the repository:
```bash
git clone https://github.com/dylandersen/agentSuggestedResponseLWC.git
cd agentSuggestedResponseLWC
```

## Deploy to your org

### Option 1: Salesforce CLI (recommended)

1. Install [Salesforce CLI](https://developer.salesforce.com/tools/sfdxcli).

2. Authenticate with your org:
   ```bash
   sf org login web --alias myorg
   ```

3. Deploy from the project root:
   ```bash
   sf project deploy start --source-dir force-app
   ```

4. Assign the **Agent Suggested Response** LWC to a Case record page:
   - Go to **Setup → Object Manager → Case → Lightning Record Pages**
   - Edit the Case record page used by your Service Console (or create one)
   - Add the **Agent Suggested Response** component to the layout
   - Save and activate

### Option 2: VS Code with Salesforce extensions

1. Open the project in VS Code and install the [Salesforce Extension Pack](https://marketplace.visualstudio.com/items?itemName=salesforce.salesforcedx-vscode).

2. Deploy with **SFDX: Deploy Source to Org** or right-click `force-app` and choose **Deploy Source to Org**.

3. Add the component to your Case record page as in Step 4 above.

### Option 3: Change Sets

1. Create an outbound change set in the source org with:
   - `AgentSuggestedResponseController` (Apex)
   - `AgentSuggestedResponseControllerTest` (Apex)
   - `agentSuggestedResponse` (LWC)
   - `AgentforceRGBIcon` (Static Resource)
2. Upload and deploy the change set to the target org.
3. Add the component to the Case record page as in Step 4 above.

## Static resource

The component uses a static resource (`AgentforceRGBIcon`) for the header icon. Ensure `force-app/main/default/staticresources/AgentforceRGBIcon.resource` (or `.png`) exists alongside the meta file. If you omit or rename it, update the import in `agentSuggestedResponse.js`:

```javascript
import AGENTFORCE_ICON from '@salesforce/resourceUrl/AgentforceRGBIcon';
```

Replace `AgentforceRGBIcon` with your resource's API name or remove the icon reference if not needed.

## License

MIT. See [LICENSE](LICENSE) for details.

---

**Before publishing to GitHub:** Update `LICENSE` with your name or organization, and ensure the `AgentforceRGBIcon` static resource includes the image file (or remove the icon reference from the LWC).
