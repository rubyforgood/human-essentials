# Renders the partner emails that a bank can customize (the distribution email
# and the monthly deadline reminder email) so the bank can preview them from
# the organization settings page.
#
# Messages built here are only rendered, never delivered. They reuse the real
# email templates, but fill in the template variables (partner name, dates,
# etc.) with fixed example values instead of data from the bank.
class EmailTemplatePreviewMailer < ApplicationMailer
  EMAIL_TYPES = %w[distribution reminder].freeze

  EXAMPLE_PARTNER_NAME = "Example Partner Agency"
  EXAMPLE_PARTNER_EMAIL = "partner@example.com"
  EXAMPLE_DELIVERY_METHOD = "picked up"
  EXAMPLE_COMMENT = "Please include extra size 4 diapers if you have them."
  DISTRIBUTION_SUBJECT = "Your Distribution"

  # Mirrors DistributionMailer#partner_mailer for a new distribution.
  def distribution(organization, email_text)
    @partner = example_partner(organization)
    @from_email = organization.email.presence || organization.users.first&.email
    @distribution_changes = {}
    @default_email_text = ActionText::RichText.new(body: email_text)
    @default_email_text_interpolated = TextInterpolatorService.new(@default_email_text.body.to_s, {
      delivery_method: EXAMPLE_DELIVERY_METHOD,
      distribution_date: example_distribution_date.strftime("%m/%d/%Y"),
      partner_name: @partner.name,
      comment: EXAMPLE_COMMENT
    }).call

    mail(to: EXAMPLE_PARTNER_EMAIL,
      subject: "#{DISTRIBUTION_SUBJECT} from #{organization.name}",
      template_path: "distribution_mailer",
      template_name: "partner_mailer")
  end

  # Mirrors ReminderDeadlineMailer#notify_deadline.
  def reminder(organization, email_text)
    @organization = organization
    @partner = example_partner(organization)
    @deadline = example_deadline
    reminder_email_text = ActionText::RichText.new(body: email_text)
    @reminder_email_text_interpolated = TextInterpolatorService.new(reminder_email_text.body.to_s, {
      partner_name: @partner.name
    }).call

    mail(to: EXAMPLE_PARTNER_EMAIL,
      subject: "#{organization.name} Deadline Reminder",
      template_path: "reminder_deadline_mailer",
      template_name: "notify_deadline")
  end

  private

  def example_partner(organization)
    Partner.new(name: EXAMPLE_PARTNER_NAME, email: EXAMPLE_PARTNER_EMAIL, organization: organization)
  end

  def example_distribution_date
    Time.zone.today + 7.days
  end

  def example_deadline
    Time.zone.today.next_month.beginning_of_month + 9.days
  end
end
