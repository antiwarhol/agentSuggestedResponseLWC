/**
 * @description Apex controller for the Agent Suggested Response LWC.
 * Gathers Case, Chatter, emails, and related data to generate AI-powered
 * email responses to the contact on a case.
 * @author Agentforce
 */
public with sharing class AgentSuggestedResponseController {
  /**
   * Generates an AI-suggested email response to the contact on the case.
   * @param caseId The Case record ID
   * @param revisionPrompt Optional. User-provided instruction for revising the email (e.g., "make it more friendly and detailed").
   * @return Response wrapper with emailBody, contactName, contactEmail, or error
   */
  @AuraEnabled(cacheable=false)
  public static EmailResponseResult generateEmailResponse(
    String caseId,
    String revisionPrompt,
    String modelName
  ) {
    EmailResponseResult result = new EmailResponseResult();

    if (String.isBlank(caseId)) {
      result.error = 'Case ID is required.';
      return result;
    }

    try {
      List<Case> caseList = queryCaseData(caseId);
      if (caseList.isEmpty()) {
        result.error = 'Case not found with ID: ' + caseId;
        return result;
      }

      Case currentCase = caseList[0];
      CaseData caseData = new CaseData();
      caseData.caseRecord = currentCase;

      if (currentCase.ContactId != null) {
        List<Contact> contacts = queryContactData(currentCase.ContactId);
        if (!contacts.isEmpty()) {
          caseData.contact = contacts[0];
          result.contactName = contacts[0].Name;
          result.contactEmail = contacts[0].Email;
        }
      }

      if (currentCase.AccountId != null) {
        List<Account> accounts = queryAccountData(currentCase.AccountId);
        if (!accounts.isEmpty()) {
          caseData.account = accounts[0];
        }
      }

      caseData.emails = queryEmailMessages(caseId);
      caseData.chatterPosts = queryChatterPosts(caseId);

      Set<Id> feedItemIds = new Set<Id>();
      for (FeedItem post : caseData.chatterPosts) {
        feedItemIds.add(post.Id);
      }
      if (!feedItemIds.isEmpty()) {
        caseData.chatterComments = queryChatterComments(feedItemIds);
      }

      caseData.caseComments = queryCaseComments(caseId);

      String promptText = buildEmailPrompt(caseData, revisionPrompt);
      String emailBody = callModelsAPI(promptText, modelName);

      if (String.isNotBlank(emailBody) && !emailBody.startsWith('<p>Error')) {
        result.emailBody = emailBody;
      } else {
        result.error = String.isNotBlank(emailBody)
          ? emailBody.replaceAll('<[^>]+>', '').trim()
          : 'No response received from AI. Please verify Einstein Generative AI is enabled.';
      }
    } catch (Exception e) {
      System.debug(
        LoggingLevel.ERROR,
        'AgentSuggestedResponseController error: ' + e.getMessage()
      );
      System.debug(
        LoggingLevel.ERROR,
        'Stack Trace: ' + e.getStackTraceString()
      );
      result.error = 'Error generating response: ' + e.getMessage();
    }

    return result;
  }

  private static List<Case> queryCaseData(String caseId) {
    return [
      SELECT
        Id,
        CaseNumber,
        Subject,
        Description,
        Status,
        Priority,
        Type,
        Origin,
        CreatedDate,
        ContactId,
        AccountId,
        OwnerId,
        Owner.Name
      FROM Case
      WHERE Id = :caseId
      LIMIT 1
    ];
  }

  private static List<Contact> queryContactData(String contactId) {
    return [
      SELECT Id, Name, FirstName, Email, Phone, Title
      FROM Contact
      WHERE Id = :contactId
      LIMIT 1
    ];
  }

  private static List<Account> queryAccountData(String accountId) {
    return [
      SELECT Id, Name, Type, Industry
      FROM Account
      WHERE Id = :accountId
      LIMIT 1
    ];
  }

  private static List<EmailMessage> queryEmailMessages(String caseId) {
    try {
      return [
        SELECT
          Id,
          Subject,
          TextBody,
          FromAddress,
          ToAddress,
          MessageDate,
          Incoming,
          Status,
          CreatedDate
        FROM EmailMessage
        WHERE RelatedToId = :caseId
        ORDER BY MessageDate DESC
        LIMIT 100
      ];
    } catch (Exception e) {
      System.debug(
        LoggingLevel.WARN,
        'Error querying EmailMessages: ' + e.getMessage()
      );
      return new List<EmailMessage>();
    }
  }

  private static List<FeedItem> queryChatterPosts(String caseId) {
    try {
      return [
        SELECT Id, Body, Type, CreatedDate, CreatedBy.Name, CreatedById
        FROM FeedItem
        WHERE ParentId = :caseId
        ORDER BY CreatedDate DESC
        LIMIT 50
      ];
    } catch (Exception e) {
      System.debug(
        LoggingLevel.WARN,
        'Error querying FeedItem: ' + e.getMessage()
      );
      return new List<FeedItem>();
    }
  }

  private static List<FeedComment> queryChatterComments(Set<Id> feedItemIds) {
    try {
      return [
        SELECT Id, CommentBody, CreatedDate, CreatedBy.Name, FeedItemId
        FROM FeedComment
        WHERE FeedItemId IN :feedItemIds
        ORDER BY CreatedDate DESC
        LIMIT 200
      ];
    } catch (Exception e) {
      System.debug(
        LoggingLevel.WARN,
        'Error querying FeedComment: ' + e.getMessage()
      );
      return new List<FeedComment>();
    }
  }

  private static List<CaseComment> queryCaseComments(String caseId) {
    try {
      return [
        SELECT Id, CommentBody, CreatedDate, IsPublished, CreatedBy.Name
        FROM CaseComment
        WHERE ParentId = :caseId
        ORDER BY CreatedDate DESC
        LIMIT 50
      ];
    } catch (Exception e) {
      System.debug(
        LoggingLevel.WARN,
        'Error querying CaseComment: ' + e.getMessage()
      );
      return new List<CaseComment>();
    }
  }

  private static String buildEmailPrompt(CaseData caseData, String revisionPrompt) {
    List<String> promptParts = new List<String>();
    String runningUserName = UserInfo.getName();
    String orgName = UserInfo.getOrganizationName();
    String contactFirstName = caseData.contact != null && String.isNotBlank(caseData.contact.FirstName)
      ? caseData.contact.FirstName
      : (caseData.contact != null ? caseData.contact.Name : 'there');

    promptParts.add(
      'You are an expert customer service representative. Generate a professional, empathetic email response '
      + 'to the contact on this case. Your goal is to address their issue and help resolve it.\n\n'
    );
    promptParts.add(
      '**CONTEXT:** Today is ' + Datetime.now().format('MMMM d, yyyy') + '. '
      + 'The service rep\'s name is ' + runningUserName + ' and the company is ' + orgName + '.\n\n'
    );

    promptParts.add('## CASE RECORD\n');
    promptParts.add('- Case Number: ' + safeStr(caseData.caseRecord.CaseNumber) + '\n');
    promptParts.add('- Subject: ' + safeStr(caseData.caseRecord.Subject) + '\n');
    promptParts.add('- Status: ' + safeStr(caseData.caseRecord.Status) + '\n');
    promptParts.add('- Priority: ' + safeStr(caseData.caseRecord.Priority) + '\n');
    promptParts.add('- Type: ' + safeStr(caseData.caseRecord.Type) + '\n');
    promptParts.add('- Origin: ' + safeStr(caseData.caseRecord.Origin) + '\n');
    if (caseData.caseRecord.Description != null) {
      String descriptionText = caseData.caseRecord.Description.length() > 800
        ? caseData.caseRecord.Description.substring(0, 800) + '...'
        : caseData.caseRecord.Description;
      promptParts.add('- Description: ' + descriptionText + '\n');
    }

    if (caseData.contact != null) {
      promptParts.add('\n## CONTACT\n');
      promptParts.add('- Name: ' + safeStr(caseData.contact.Name) + '\n');
      promptParts.add('- Email: ' + safeStr(caseData.contact.Email) + '\n');
      promptParts.add('- Title: ' + safeStr(caseData.contact.Title) + '\n');
    }

    if (caseData.account != null) {
      promptParts.add('\n## ACCOUNT\n');
      promptParts.add('- Account: ' + safeStr(caseData.account.Name) + '\n');
    }

    if (!caseData.emails.isEmpty()) {
      promptParts.add('\n## EMAIL THREAD (newest first)\n');
      Integer emailCount = 0;
      for (EmailMessage email : caseData.emails) {
        emailCount++;
        String direction = email.Incoming ? 'INBOUND from customer' : 'OUTBOUND from agent';
        promptParts.add(
          emailCount + '. [' + direction + '] '
          + (email.MessageDate != null ? email.MessageDate.format() : 'N/A')
          + ' | Subject: ' + safeStr(email.Subject) + '\n'
        );
        if (email.TextBody != null) {
          String bodyText = email.TextBody.length() > 500
            ? email.TextBody.substring(0, 500) + '...'
            : email.TextBody;
          promptParts.add('   Body: ' + bodyText + '\n');
        }
        if (emailCount >= 10) break;
      }
    }

    if (!caseData.chatterPosts.isEmpty()) {
      promptParts.add('\n## CHATTER POSTS\n');
      Integer postCount = 0;
      for (FeedItem post : caseData.chatterPosts) {
        postCount++;
        String author = (post.CreatedBy != null && post.CreatedBy.Name != null) ? post.CreatedBy.Name : 'User';
        promptParts.add(
          '- ' + author + ' (' + (post.CreatedDate != null ? post.CreatedDate.format() : 'N/A') + '): '
        );
        if (post.Body != null) {
          promptParts.add(post.Body.length() > 300 ? post.Body.substring(0, 300) + '...' : post.Body);
        }
        promptParts.add('\n');
        if (postCount >= 10) break;
      }
    }

    if (!caseData.chatterComments.isEmpty()) {
      promptParts.add('\n## CHATTER COMMENTS\n');
      Integer commentCount = 0;
      for (FeedComment comment : caseData.chatterComments) {
        if (comment.CommentBody != null) {
          commentCount++;
          String author = (comment.CreatedBy != null && comment.CreatedBy.Name != null) ? comment.CreatedBy.Name : 'User';
          promptParts.add(
            '- ' + author + ': '
            + (comment.CommentBody.length() > 200 ? comment.CommentBody.substring(0, 200) + '...' : comment.CommentBody)
            + '\n'
          );
          if (commentCount >= 10) break;
        }
      }
    }

    if (!caseData.caseComments.isEmpty()) {
      promptParts.add('\n## CASE COMMENTS\n');
      Integer commentCount = 0;
      for (CaseComment comment : caseData.caseComments) {
        if (comment.CommentBody != null) {
          commentCount++;
          String author = (comment.CreatedBy != null && comment.CreatedBy.Name != null) ? comment.CreatedBy.Name : 'User';
          promptParts.add(
            '- ' + author + ': '
            + (comment.CommentBody.length() > 200 ? comment.CommentBody.substring(0, 200) + '...' : comment.CommentBody)
            + '\n'
          );
          if (commentCount >= 10) break;
        }
      }
    }

    promptParts.add('\n## OUTPUT INSTRUCTIONS\n\n');
    promptParts.add(
      'Generate ONLY the email body (no subject line). Use HTML format with <br/> for line breaks. '
      + 'Address the contact by first name: "Hi ' + contactFirstName + ',". '
      + 'Keep the email professional, empathetic, and under 200 words. Do not use em dashes (—); use regular hyphens or rephrase instead. '
      + 'Reference specific details from their emails, Chatter, or case description. '
      + 'Provide actionable next steps or resolution. '
      + 'End with a professional sign-off: "Best regards," followed by a blank line, then ' + runningUserName + ' on one line and ' + orgName + ' on the next line (e.g., "Best regards,\n\n' + runningUserName + '\n' + orgName + '").\n\n'
    );
    if (String.isNotBlank(revisionPrompt)) {
      promptParts.add(
        '**USER REVISION REQUEST:** The user wants you to revise the email with these additional instructions: '
        + revisionPrompt.trim()
        + '\n\nApply this revision while keeping the email professional and appropriately formatted.\n\n'
      );
    }
    promptParts.add(
      '**CRITICAL:** Return clean HTML only. No markdown code blocks. No extra explanation. Start directly with the greeting.'
    );

    return String.join(promptParts, '');
  }

  private static String safeStr(String value) {
    return String.isNotBlank(value) ? value : 'N/A';
  }

  private static String callModelsAPI(String promptText, String selectedModel) {
    try {
      String resolvedModel = String.isNotBlank(selectedModel) ? selectedModel : 'sfdc_ai__DefaultVertexAIGemini30Flash';
      aiplatform.ModelsAPI.createGenerations_Request request = new aiplatform.ModelsAPI.createGenerations_Request();
      request.modelName = resolvedModel;

      aiplatform.ModelsAPI_GenerationRequest requestBody = new aiplatform.ModelsAPI_GenerationRequest();
      request.body = requestBody;
      requestBody.prompt = promptText;

      aiplatform.ModelsAPI modelsAPI = new aiplatform.ModelsAPI();
      aiplatform.ModelsAPI.createGenerations_Response response = modelsAPI.createGenerations(
        request
      );

      if (response.Code200 != null && response.Code200.generation != null) {
        return response.Code200.generation.generatedText;
      }
      return 'No response received from AI. Please verify Einstein Generative AI is enabled.';
    } catch (aiplatform.ModelsAPI.createGenerations_ResponseException e) {
      System.debug(
        LoggingLevel.ERROR,
        'Models API Response Exception: ' + e.getMessage()
      );
      return '<p>Error: ' + e.getMessage() + '. Ensure Einstein AI is enabled in Setup.</p>';
    } catch (Exception e) {
      System.debug(LoggingLevel.ERROR, 'Models API Error: ' + e.getMessage());
      return '<p>Error: ' + e.getMessage() + '</p>';
    }
  }

  private class CaseData {
    private Case caseRecord;
    private Contact contact;
    private Account account;
    private List<EmailMessage> emails;
    private List<FeedItem> chatterPosts;
    private List<FeedComment> chatterComments;
    private List<CaseComment> caseComments;

    private CaseData() {
      this.emails = new List<EmailMessage>();
      this.chatterPosts = new List<FeedItem>();
      this.chatterComments = new List<FeedComment>();
      this.caseComments = new List<CaseComment>();
    }
  }

  /**
   * Wrapper for LWC response
   */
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
