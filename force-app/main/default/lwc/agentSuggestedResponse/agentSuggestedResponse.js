import { LightningElement, api, track } from 'lwc';
import generateEmailResponse from '@salesforce/apex/AgentSuggestedResponseController.generateEmailResponse';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import AGENTFORCE_ICON from '@salesforce/resourceUrl/AgentforceRGBIcon';
import GEMINI_LOGO from '@salesforce/resourceUrl/Gemini';
import OPENAI_LOGO from '@salesforce/resourceUrl/OpenAI';
import CLAUDE_LOGO from '@salesforce/resourceUrl/Claude';

// Available AI models shown in the model picker dropdown
const MODELS = [
  { id: 'sfdc_ai__DefaultVertexAIGemini30Flash',          label: 'Gemini Flash 3.0', logoKey: 'gemini', premium: false },
  { id: 'sfdc_ai__DefaultVertexAIGeminiPro30',            label: 'Gemini Pro 3.0',   logoKey: 'gemini', premium: false },
  { id: 'sfdc_ai__DefaultGPT5',                           label: 'GPT-5',            logoKey: 'openai', premium: false },
  { id: 'sfdc_ai__DefaultGPT52',                          label: 'GPT-5.2',          logoKey: 'openai', premium: false },
  { id: 'sfdc_ai__DefaultBedrockAnthropicClaude45Sonnet', label: 'Sonnet 4.5',       logoKey: 'claude', premium: false },
  { id: 'sfdc_ai__DefaultBedrockAnthropicClaude45Opus',   label: 'Opus 4.5',         logoKey: 'claude', premium: true  }
];

// Maps provider keys to their imported static resource logos
const LOGO_MAP = {
  gemini: GEMINI_LOGO,
  openai: OPENAI_LOGO,
  claude: CLAUDE_LOGO
};

const DEFAULT_MODEL = MODELS[0].id;

export default class AgentSuggestedResponse extends LightningElement {
  @api recordId; // Case record ID injected by the record page

  // ─── Component State ───────────────────────────────────────────────
  @track emailBody = '';
  @track contactName = '';
  @track contactEmail = '';
  @track errorMessage = '';
  @track isLoading = false;
  @track currentLoadingMessage = '';
  @track showReviseModal = false;
  @track revisionPromptText = '';
  @track selectedModelId = DEFAULT_MODEL;
  @track isModelPickerOpen = false;

  agentforceIcon = AGENTFORCE_ICON;

  // Rotating status messages shown during AI generation
  loadingMessages = [
    'Analyzing case with Agentforce...',
    'Reviewing Chatter and emails...',
    'Generating response...',
  ];
  loadingMessageInterval = null;
  loadingMessageIndex = 0;

  CACHE_KEY_PREFIX = 'agentSuggestedResponse_cache_'; // sessionStorage key prefix per Case

  disconnectedCallback() {
    this.stopLoadingMessages();
  }

  // ─── Loading Message Rotation ────────────────────────────────────────

  /** Cycles through loading status messages every 2.5s while AI generates. */
  startLoadingMessages() {
    this.loadingMessageIndex = 0;
    this.currentLoadingMessage = this.loadingMessages[this.loadingMessageIndex];

    this.loadingMessageInterval = setInterval(() => {
      this.loadingMessageIndex =
        (this.loadingMessageIndex + 1) % this.loadingMessages.length;
      this.currentLoadingMessage =
        this.loadingMessages[this.loadingMessageIndex];
    }, 2500);
  }

  stopLoadingMessages() {
    if (this.loadingMessageInterval) {
      clearInterval(this.loadingMessageInterval);
      this.loadingMessageInterval = null;
    }
    this.currentLoadingMessage = '';
  }

  // ─── Generate / Revise Handlers ─────────────────────────────────────

  /** Initial generation — no revision prompt. */
  handleGenerate() {
    this.runGeneration(null);
  }

  /** Opens the revision modal so the user can provide custom instructions. */
  handleRevise() {
    this.revisionPromptText = '';
    this.showReviseModal = true;
  }

  handleRevisionPromptChange(event) {
    this.revisionPromptText = event.detail?.value ?? event.target?.value ?? '';
  }

  handleCloseReviseModal() {
    this.showReviseModal = false;
    this.revisionPromptText = '';
  }

  handleBackdropClick() {
    this.handleCloseReviseModal();
  }

  handleApplyRevision() {
    const prompt = this.revisionPromptText?.trim() || '';
    this.handleCloseReviseModal();
    this.runGeneration(prompt);
  }

  /**
   * Core method: calls the Apex controller to generate (or revise) the email.
   * Clears prior results on fresh generation; preserves them during revision
   * so the user sees the old email with a loading overlay.
   */
  runGeneration(revisionPrompt) {
    if (!this.recordId) {
      this.dispatchEvent(
        new ShowToastEvent({
          title: 'Error',
          message: 'No case record available.',
          variant: 'error',
        })
      );
      return;
    }

    this.isLoading = true;
    this.errorMessage = '';
    if (!revisionPrompt) {
      this.emailBody = '';
      this.contactName = '';
      this.contactEmail = '';
    }
    this.startLoadingMessages();

    generateEmailResponse({
      caseId: this.recordId,
      revisionPrompt: revisionPrompt || null,
      modelName: this.selectedModelId,
    })
      .then((result) => {
        if (result.error) {
          this.errorMessage = result.error;
        } else {
          this.emailBody = result.emailBody || '';
          this.contactName = result.contactName || '';
          this.contactEmail = result.contactEmail || '';
          this.saveToCache();
        }
      })
      .catch((error) => {
        this.errorMessage =
          error.body?.message || error.message || 'Failed to generate response.';
        this.dispatchEvent(
          new ShowToastEvent({
            title: 'Error',
            message: this.errorMessage,
            variant: 'error',
          })
        );
      })
      .finally(() => {
        this.isLoading = false;
        this.stopLoadingMessages();
      });
  }

  // ─── Session Cache ──────────────────────────────────────────────────
  // Persists the last generated response per Case in sessionStorage so it
  // survives tab navigation within the same browser session.

  saveToCache() {
    if (!this.recordId || !this.emailBody) return;
    try {
      const key = this.CACHE_KEY_PREFIX + this.recordId;
      sessionStorage.setItem(key, JSON.stringify({
        emailBody: this.emailBody,
        contactName: this.contactName || '',
        contactEmail: this.contactEmail || '',
      }));
    } catch (e) {
      /* ignore storage errors */
    }
  }

  getCachedResponse() {
    if (!this.recordId) return null;
    try {
      const raw = sessionStorage.getItem(this.CACHE_KEY_PREFIX + this.recordId);
      return raw ? JSON.parse(raw) : null;
    } catch (e) {
      return null;
    }
  }

  handleShowCachedResponse() {
    const cached = this.getCachedResponse();
    if (!cached) return;
    this.emailBody = cached.emailBody || '';
    this.contactName = cached.contactName || '';
    this.contactEmail = cached.contactEmail || '';
    this.errorMessage = '';
    this.dispatchEvent(
      new ShowToastEvent({
        title: 'Restored',
        message: 'Showing last generated response.',
        variant: 'success',
      })
    );
  }

  handleCopyToClipboard() {
    const plainText = this.htmlToPlainTextWithBreaks(this.emailBody);
    navigator.clipboard
      .writeText(plainText)
      .then(() => {
        this.dispatchEvent(
          new ShowToastEvent({
            title: 'Copied',
            message: 'Email copied to clipboard.',
            variant: 'success',
          })
        );
      })
      .catch(() => {
        this.dispatchEvent(
          new ShowToastEvent({
            title: 'Error',
            message: 'Could not copy to clipboard.',
            variant: 'error',
          })
        );
      });
  }

  /**
   * Converts HTML to plain text while preserving line breaks and paragraph spacing.
   */
  htmlToPlainTextWithBreaks(html) {
    if (!html) return '';
    const withBreaks = html
      .replace(/<br\s*\/?>/gi, '\n')
      .replace(/<\/p>\s*<p[^>]*>/gi, '\n\n')
      .replace(/<\/p>/gi, '\n\n')
      .replace(/<\/div>/gi, '\n')
      .replace(/<\/li>/gi, '\n');
    const tmp = document.createElement('div');
    tmp.innerHTML = withBreaks;
    return (tmp.textContent || tmp.innerText || '')
      .replace(/\n{3,}/g, '\n\n')
      .trim();
  }

  // ─── Model Picker ──────────────────────────────────────────────────
  // Dropdown that lets the user switch between AI models (Gemini, GPT, Claude).

  get modelOptions() {
    return MODELS.map((m) => ({
      ...m,
      logo: LOGO_MAP[m.logoKey],
      isActive: m.id === this.selectedModelId,
      itemClass: 'model-item' + (m.id === this.selectedModelId ? ' model-item-active' : ''),
      logoClass: 'model-logo' + (m.logoKey === 'openai' ? ' model-logo-openai' : '')
    }));
  }

  get modelBtnClass() {
    return 'model-btn' + (this.isModelPickerOpen ? ' model-btn-open' : '');
  }

  get selectedModelLogo() {
    const model = MODELS.find((m) => m.id === this.selectedModelId);
    return model ? LOGO_MAP[model.logoKey] : LOGO_MAP[MODELS[0].logoKey];
  }

  get selectedModelLogoClass() {
    const model = MODELS.find((m) => m.id === this.selectedModelId);
    const key = model ? model.logoKey : MODELS[0].logoKey;
    return 'model-btn-logo' + (key === 'openai' ? ' model-btn-logo-openai' : '');
  }

  handleModelPickerToggle(event) {
    event.stopPropagation();
    this.isModelPickerOpen = !this.isModelPickerOpen;
  }

  handleModelPickerClose() {
    this.isModelPickerOpen = false;
  }

  handleModelSelect(event) {
    event.stopPropagation();
    const newModelId = event.currentTarget.dataset.modelId;
    if (!newModelId || newModelId === this.selectedModelId) {
      this.isModelPickerOpen = false;
      return;
    }
    this.selectedModelId = newModelId;
    this.isModelPickerOpen = false;
  }

  // ─── Computed Getters for Template Rendering ─────────────────────────

  /** True when generating for the first time (no prior result to show). */
  get isLoadingWithoutResult() {
    return this.isLoading && !this.hasResult;
  }

  /** True when revising — shows the old email blurred with a spinner overlay. */
  get isRevising() {
    return this.isLoading && this.hasResult;
  }

  get resultWrapperClass() {
    return 'result-wrapper' + (this.isRevising ? ' result-wrapper--revising' : '');
  }

  get showEmptyState() {
    return !this.isLoading && !this.hasResult && !this.hasError;
  }

  get hasError() {
    return Boolean(this.errorMessage);
  }

  get hasResult() {
    return Boolean(this.emailBody);
  }

  get resultContentClass() {
    return 'result-content' + (this.isRevising ? ' result-content--blurred' : '');
  }

  get contactInfo() {
    return this.contactName || this.contactEmail;
  }

  get hasCachedResponse() {
    const c = this.getCachedResponse();
    return Boolean(c && c.emailBody);
  }

  /** Plain text for display - same as copy, so no extra line breaks. */
  get emailBodyDisplay() {
    return this.htmlToPlainTextWithBreaks(this.emailBody);
  }
}
