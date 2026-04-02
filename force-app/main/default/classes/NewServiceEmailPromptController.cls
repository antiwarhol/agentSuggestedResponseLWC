public with sharing class NewServiceEmailPromptController {
  private static final String PROMPT_TEMPLATE_API_NAME = 'Generate_Service_eMail_Answer_Draft';

  @AuraEnabled(cacheable=false)
  public static EmailResponseResult generateEmailResponse(String caseId, String revisionPrompt) {
    EmailResponseResult result = new EmailResponseResult();

    if (String.isBlank(caseId)) {
      result.error = 'Case ID is required.';
      return result;
    }

    try {
      Case caseRecord = [
        SELECT Contact.Name, Contact.Email
        FROM Case
        WHERE Id = :caseId
        LIMIT 1
      ];

      if (caseRecord.Contact != null) {
        result.contactName = caseRecord.Contact.Name;
        result.contactEmail = caseRecord.Contact.Email;
      }

      ConnectApi.EinsteinPromptTemplateGenerationsInput input = buildInput(caseId, revisionPrompt);
      ConnectApi.EinsteinPromptTemplateGenerationsRepresentation output =
        ConnectApi.EinsteinLLM.generateMessagesForPromptTemplate(PROMPT_TEMPLATE_API_NAME, input);

      String generatedHtml = extractGeneratedText(output);
      if (String.isBlank(generatedHtml)) {
        result.error = 'No prompt output was returned by template ' + PROMPT_TEMPLATE_API_NAME + '.';
        return result;
      }

      result.emailBody = generatedHtml;
      return result;
    } catch (QueryException qe) {
      result.error = 'Case not found: ' + qe.getMessage();
      return result;
    } catch (Exception e) {
      result.error =
        'Failed to generate from prompt template. Verify template API name and permissions. '
        + e.getMessage();
      return result;
    }
  }

  private static ConnectApi.EinsteinPromptTemplateGenerationsInput buildInput(
    String caseId,
    String revisionPrompt
  ) {
    ConnectApi.EinsteinPromptTemplateGenerationsInput input =
      new ConnectApi.EinsteinPromptTemplateGenerationsInput();
    input.isPreview = false;
    input.additionalConfig = new ConnectApi.EinsteinLlmAdditionalConfigInput();
    input.additionalConfig.applicationName = 'PromptBuilderPreview';

    Map<String, ConnectApi.WrappedValue> params = new Map<String, ConnectApi.WrappedValue>();
    String trimmedRevision = String.isBlank(revisionPrompt) ? '' : revisionPrompt.trim();
    params.put('Input:Case', wrapRecordId(caseId));
    params.put('Input:case', wrapRecordId(caseId));
    params.put('Input:caseId', wrapText(caseId));
    params.put('Input:recordId', wrapText(caseId));
    params.put('Input:CaseId', wrapText(caseId));
    params.put('Input:caseRecord', wrapRecordId(caseId));
    params.put('Input:record', wrapRecordId(caseId));
    params.put('Input:revisionPrompt', wrapText(trimmedRevision));
    params.put('Input:instructions', wrapText(trimmedRevision));
    params.put('Input:instruction', wrapText(trimmedRevision));
    params.put('Input:reviseInstruction', wrapText(trimmedRevision));
    params.put('Input:reviseInstructions', wrapText(trimmedRevision));
    params.put('Input:revisionInstruction', wrapText(trimmedRevision));
    params.put('Input:revisionInstructions', wrapText(trimmedRevision));
    params.put('Input:additionalInstruction', wrapText(trimmedRevision));
    params.put('Input:additionalInstructions', wrapText(trimmedRevision));
    params.put('Input:userInstruction', wrapText(trimmedRevision));
    params.put('Input:userInstructions', wrapText(trimmedRevision));
    params.put('Input:languageInstruction', wrapText(trimmedRevision));
    input.inputParams = params;

    return input;
  }

  private static ConnectApi.WrappedValue wrapText(String value) {
    ConnectApi.WrappedValue wrapped = new ConnectApi.WrappedValue();
    wrapped.value = value;
    return wrapped;
  }

  private static ConnectApi.WrappedValue wrapRecordId(String recordId) {
    ConnectApi.WrappedValue wrapped = new ConnectApi.WrappedValue();
    wrapped.value = new Map<String, String>{ 'id' => recordId };
    return wrapped;
  }

  private static String extractGeneratedText(
    ConnectApi.EinsteinPromptTemplateGenerationsRepresentation output
  ) {
    if (output == null) {
      return null;
    }

    Map<String, Object> asMap = (Map<String, Object>) JSON.deserializeUntyped(JSON.serialize(output));
    if (asMap == null || !asMap.containsKey('generations')) {
      return null;
    }

    List<Object> generations = (List<Object>) asMap.get('generations');
    if (generations == null || generations.isEmpty()) {
      return null;
    }

    Map<String, Object> first = (Map<String, Object>) generations[0];
    if (first == null) {
      return null;
    }

    if (first.containsKey('text') && first.get('text') != null) {
      return String.valueOf(first.get('text'));
    }
    if (first.containsKey('generatedText') && first.get('generatedText') != null) {
      return String.valueOf(first.get('generatedText'));
    }
    if (first.containsKey('output') && first.get('output') != null) {
      return String.valueOf(first.get('output'));
    }

    return null;
  }

  public class EmailResponseResult {
    @AuraEnabled
    public String emailBody;

    @AuraEnabled
    public String contactName;

    @AuraEnabled
    public String contactEmail;

    @AuraEnabled
    public String error;
  }
}
