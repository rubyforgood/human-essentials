# Renders the emails that Human Essentials sends on a bank's behalf so the
# bank can preview them from the organization settings page.
#
# Messages built here are only rendered, never delivered. Each one reuses the
# real email's template, but fills in partners, dates, items and so on with
# fixed example values instead of data from the bank. The bank's own name and
# email still appear wherever the real email uses them.
#
# Every preview takes the same arguments: the organization and, for the
# emails whose text a bank can customize, the (possibly unsaved) custom text.
# The organization may also carry unsaved settings from the settings form.
class EmailTemplatePreviewMailer < ApplicationMailer
  helper Devise::Controllers::UrlHelpers

  # What each preview fills in with example values, for the note above it.
  EXAMPLE_DESCRIPTIONS = {
    "partner_invitation" => "an example partner",
    "partner_approval_request" => "an example partner",
    "partner_application_approved" => "an example partner",
    "partner_recertification_request" => "an example partner",
    "deadline_reminder" => "an example partner",
    "distribution_reminder" => "an example partner and distribution",
    "distribution" => "an example partner and distribution",
    "request_confirmation" => "an example partner and request",
    "request_canceled" => "an example partner and request",
    "role_added" => "an example user"
  }.freeze
  EMAIL_TYPES = EXAMPLE_DESCRIPTIONS.keys.freeze
  # Previews that use text or settings from the form, and so update as the
  # bank edits them.
  LIVE_EMAIL_TYPES = %w[partner_invitation deadline_reminder distribution request_confirmation].freeze

  def self.note_for(email_type)
    note = "Preview using #{EXAMPLE_DESCRIPTIONS.fetch(email_type)}."
    note += " It updates as you make changes, before you save." if LIVE_EMAIL_TYPES.include?(email_type)
    note
  end

  EXAMPLE_PARTNER_NAME = "Example Partner Agency"
  EXAMPLE_PARTNER_EMAIL = "partner@example.com"
  EXAMPLE_REQUESTER_NAME = "Jane Doe"
  EXAMPLE_REQUESTER_EMAIL = "jane.doe@example.com"
  EXAMPLE_USER_NAME = "Alex Smith"
  EXAMPLE_USER_EMAIL = "alex.smith@example.com"
  EXAMPLE_DELIVERY_METHOD = "picked up"
  EXAMPLE_COMMENT = "Please include extra size 4 diapers if you have them."
  EXAMPLE_REQUEST_ID = 1042
  EXAMPLE_CANCEL_REASON = "We are out of stock of the requested sizes this month."
  EXAMPLE_ITEMS = [
    ["Kids (Size 4)", 500],
    ["Kids (Size 5)", 350],
    ["Kids Pull-Ups (2T-3T)", 200],
    ["Baby Wipes (Unscented)", 120]
  ].freeze
  DISTRIBUTION_SUBJECT = "Your Distribution"

  # DistributionMailer#partner_mailer, for a new distribution.
  def distribution(organization, email_text = nil)
    @partner = example_partner(organization)
    @from_email = organization.email.presence || organization.users.first&.email
    @distribution_changes = {}
    @default_email_text = ActionText::RichText.new(body: email_text)
    @default_email_text_interpolated = TextInterpolatorService.new(@default_email_text.body.to_s, {
      delivery_method: EXAMPLE_DELIVERY_METHOD,
      distribution_date: example_distribution_time.strftime("%m/%d/%Y"),
      partner_name: @partner.name,
      comment: EXAMPLE_COMMENT
    }).call

    preview_mail("distribution_mailer", "partner_mailer",
      to: EXAMPLE_PARTNER_EMAIL,
      subject: "#{DISTRIBUTION_SUBJECT} from #{organization.name}")
  end

  # ReminderDeadlineMailer#notify_deadline.
  def deadline_reminder(organization, email_text = nil)
    @organization = organization
    @partner = example_partner(organization)
    @deadline = deadline_for(organization)
    reminder_email_text = ActionText::RichText.new(body: email_text)
    @reminder_email_text_interpolated = TextInterpolatorService.new(reminder_email_text.body.to_s, {
      partner_name: @partner.name
    }).call

    preview_mail("reminder_deadline_mailer", "notify_deadline",
      to: EXAMPLE_PARTNER_EMAIL,
      subject: "#{organization.name} Deadline Reminder")
  end

  # CustomDeviseMailer#invitation_instructions, for a partner's primary user.
  # Devise renders this template without the mailer layout.
  def partner_invitation(organization, email_text = nil)
    @organization = organization.dup.tap { |org| org.invitation_text = email_text }
    @resource = example_partner_user(example_partner(@organization))
    @token = "example"
    template = "users/mailer/invitation_instructions"

    mail(to: EXAMPLE_PARTNER_EMAIL,
      subject: "You've been invited to be a partner with #{organization.name}") do |format|
      format.text { render template, layout: false }
      format.html { render template, layout: false }
    end
  end

  # DistributionMailer#reminder_email, sent the day before a distribution.
  def distribution_reminder(organization, _email_text = nil)
    @partner = example_partner(organization)
    @distribution = Distribution.new(organization: organization, partner: @partner,
      issued_at: Time.zone.tomorrow.in_time_zone.change(hour: 10), delivery_method: :pick_up)

    preview_mail("distribution_mailer", "reminder_email",
      to: EXAMPLE_REQUESTER_EMAIL, cc: EXAMPLE_PARTNER_EMAIL,
      subject: "#{@partner.name} Distribution Reminder")
  end

  # OrganizationMailer#partner_approval_request, sent to the bank.
  def partner_approval_request(organization, _email_text = nil)
    @organization = organization
    @partner = example_partner(organization)

    preview_mail("organization_mailer", "partner_approval_request",
      to: organization.email,
      subject: "[Action Required] Approval requested for #{@partner.name}")
  end

  # PartnerMailer#application_approved.
  def partner_application_approved(organization, _email_text = nil)
    @organization = organization
    @partner = example_partner(organization)

    preview_mail("partner_mailer", "application_approved",
      to: EXAMPLE_PARTNER_EMAIL, subject: "Application Approved")
  end

  # PartnerMailer#recertification_request.
  def partner_recertification_request(organization, _email_text = nil)
    @organization = organization
    @partner = example_partner(organization)

    preview_mail("partner_mailer", "recertification_request",
      to: EXAMPLE_PARTNER_EMAIL,
      subject: "[Action Required] Please Update Your Agency Information")
  end

  # RequestsConfirmationMailer#confirmation_email, sent when a partner makes a
  # request. The bank is copied only if it has chosen to receive these emails.
  def request_confirmation(organization, _email_text = nil)
    @organization = organization
    @partner = example_partner(organization)
    @requester_user_name = EXAMPLE_REQUESTER_NAME
    @item_requests = EXAMPLE_ITEMS.map do |name, quantity|
      Partners::ItemRequest.new(name: name, quantity: quantity.to_s)
    end
    cc = [EXAMPLE_PARTNER_EMAIL]
    cc << organization.email if organization.receive_email_on_requests && organization.email.present?

    preview_mail("requests_confirmation_mailer", "confirmation_email",
      to: EXAMPLE_REQUESTER_EMAIL, cc: cc,
      subject: "#{organization.name} - Requests Confirmation")
  end

  # RequestMailer#request_cancel_partner_notification, sent when the bank
  # cancels a partner's request.
  def request_canceled(organization, _email_text = nil)
    @organization = organization
    @partner = example_partner(organization)
    @request = Request.new(id: EXAMPLE_REQUEST_ID, organization: organization, partner: @partner,
      discard_reason: EXAMPLE_CANCEL_REASON)
    @formatted_requested_items = EXAMPLE_ITEMS.map { |name, quantity| {name: name, quantity: quantity} }
      .sort_by { |item| item[:name] }

    preview_mail("request_mailer", "request_cancel_partner_notification",
      to: [EXAMPLE_PARTNER_EMAIL, EXAMPLE_REQUESTER_EMAIL],
      subject: "Your essentials request (##{EXAMPLE_REQUEST_ID}) has been canceled.")
  end

  # UserMailer#role_added, sent when an existing user is added to the bank.
  def role_added(organization, _email_text = nil)
    @user = User.new(name: EXAMPLE_USER_NAME, email: EXAMPLE_USER_EMAIL)
    @resource = organization
    @roles = [Role::ORG_USER]

    preview_mail("user_mailer", "role_added",
      to: EXAMPLE_USER_EMAIL, subject: "Role Added")
  end

  private

  def preview_mail(template_path, template_name, **headers)
    mail(template_path: template_path, template_name: template_name, **headers)
  end

  def example_partner(organization)
    Partner.new(id: 0, name: EXAMPLE_PARTNER_NAME, email: EXAMPLE_PARTNER_EMAIL, organization: organization)
  end

  # User#partner goes through the user's roles, so it can't be set on an
  # unsaved user; stub it, and make the user the partner's primary user.
  def example_partner_user(partner)
    user = User.new(email: EXAMPLE_PARTNER_EMAIL, invitation_sent_at: Time.current)
    user.define_singleton_method(:partner) { partner }
    partner.define_singleton_method(:primary_user) { user }
    user
  end

  def example_distribution_time
    (Time.zone.today + 7.days).in_time_zone.change(hour: 10)
  end

  # The deadline the next reminder will give, as the settings page describes
  # it: the deadline day following the next reminder date. Falls back to an
  # example date while the settings are blank or out of range.
  def deadline_for(organization)
    deadline_day = organization.deadline_day
    if deadline_day.present? &&
        deadline_day.between?(ReminderScheduleService::MIN_DAY_OF_MONTH, ReminderScheduleService::MAX_DAY_OF_MONTH)
      deadline = DeadlineService.new(deadline_day: deadline_day,
        today: organization.reminder_schedule&.next_occurrence&.to_date).next_deadline
    end
    deadline || example_deadline
  end

  def example_deadline
    Time.zone.today.next_month.beginning_of_month + 9.days
  end
end
