# Provides limited R/W to a scope-limited organization resource (member-routes-only)
class OrganizationsController < ApplicationController
  before_action :authorize_admin, except: [:show]
  before_action :authorize_user, only: [:show]

  def show
    @organization = current_organization
    @header_link = dashboard_path
    @default_storage_location = StorageLocation.find_by(id: @organization.default_storage_location) if @organization.default_storage_location
    @intake_storage_location = StorageLocation.find_by(id: @organization.intake_location) if @organization.intake_location
    @users = @organization.users.with_discarded.includes(:roles, :organization).alphabetized
  end

  def edit
    @organization = current_organization
  end

  def update
    @organization = current_organization
    @organization.reminder_schedule.assign_attributes(reminder_schedule_params)
    if OrganizationUpdateService.update(@organization, organization_params)
      redirect_to organization_path, notice: "Updated your organization!"
    else
      flash.now[:error] = @organization.errors.full_messages.join("\n")
      render :edit
    end
  end

  # Renders one of the emails sent on the bank's behalf, filled in with example
  # values. It uses the (possibly unsaved) custom text and settings from the
  # edit form; they are applied to the organization in memory, never saved.
  def email_preview
    # Look the type up in the allowlist so only its own strings are ever sent.
    email_type = EmailTemplatePreviewMailer::EMAIL_TYPES.find { |type| type == params[:email_type] }
    return head(:bad_request) unless email_type

    organization = current_organization
    organization.assign_attributes(email_preview_settings_params)
    organization.reminder_schedule.assign_attributes(email_preview_reminder_schedule_params)

    @email = EmailTemplatePreviewMailer.public_send(email_type, organization, params[:email_text].to_s).message
    render partial: "shared/email_preview", locals: {email: @email, note: EmailTemplatePreviewMailer.note_for(email_type)}
  end

  def invite_user
    UserInviteService.invite(email: params[:email],
      name: params[:name],
      roles: [Role::ORG_USER],
      resource: Organization.find(params[:org]))
    redirect_to organization_path, notice: "User invited to organization!"
  rescue => e
    redirect_to organization_path, alert: e.message
  end

  def resend_user_invitation
    user = User.find(params[:user_id])
    user.invite!
    redirect_to organization_path, notice: "User re-invited to organization!"
  end

  def promote_to_org_admin
    user = User.find(params[:user_id])
    raise ActiveRecord::RecordNotFound unless user.has_role?(Role::ORG_USER, current_organization)
    begin
      AddRoleService.call(user_id: user.id,
        resource_type: Role::ORG_ADMIN,
        resource_id: current_organization.id)
      redirect_to user_update_redirect_path, notice: "User has been promoted!"
    rescue => e
      redirect_back_or_to(organization_path, alert: e.message)
    end
  end

  def demote_to_user
    user = User.find(params[:user_id])
    raise ActiveRecord::RecordNotFound unless user.has_role?(Role::ORG_ADMIN, current_organization)
    begin
      RemoveRoleService.call(user_id: params[:user_id],
        resource_type: Role::ORG_ADMIN,
        resource_id: current_organization.id)
      redirect_to user_update_redirect_path, notice: "User has been demoted!"
    rescue => e
      redirect_back_or_to(organization_path, alert: e.message)
    end
  end

  def remove_user
    user = User.find(params[:user_id])
    raise ActiveRecord::RecordNotFound unless user.has_role?(Role::ORG_USER, current_organization)
    begin
      RemoveRoleService.call(user_id: params[:user_id],
        resource_type: Role::ORG_USER,
        resource_id: current_organization.id)
      redirect_to user_update_redirect_path, notice: "User has been removed!"
    rescue => e
      redirect_back_or_to(organization_path, alert: e.message)
    end
  end

  private

  def authorize_user
    verboten! unless current_user.has_cached_role?(Role::SUPER_ADMIN) ||
      current_user.has_cached_role?(Role::ORG_USER, current_organization)
  end

  def organization_params
    request_type_formatter(params)

    params.require(:organization).permit(
      :name, :street, :city, :state,
      :zipcode, :email, :url, :logo, :intake_location,
      :default_storage_location, :default_email_text, :reminder_email_text,
      :invitation_text, :reminder_schedule_definition, :deadline_day,
      :repackage_essentials, :distribute_monthly,
      :ndbn_member_id, :enable_child_based_requests,
      :enable_individual_requests, :enable_quantity_based_requests,
      :ytd_on_distribution_printout, :one_step_partner_invite,
      :hide_value_columns_on_receipt, :hide_package_column_on_receipt,
      :signature_for_distribution_pdf, :receive_email_on_requests,
      :deadline_reminders_enabled, :distribution_reminders_enabled,
      :bank_is_set_up,
      :include_in_kind_values_in_exported_files,
      :include_packages_in_distribution_export,
      partner_form_fields: [],
      request_unit_names: []
    )
  end

  # The settings an email preview may use before they are saved.
  def email_preview_settings_params
    params.fetch(:organization, {}).permit(:deadline_day, :receive_email_on_requests)
  end

  def email_preview_reminder_schedule_params
    params.fetch(:organization, {}).fetch(:reminder_schedule_service, {}).permit([*ReminderScheduleService::REMINDER_SCHEDULE_FIELDS])
  end

  def reminder_schedule_params
    params.require(:organization).fetch(:reminder_schedule_service, {}).permit([*ReminderScheduleService::REMINDER_SCHEDULE_FIELDS])
  end

  def request_type_formatter(params)
    if params[:organization][:enable_individual_requests] == "false"
      params[:organization][:enable_child_based_requests] = false
    end

    if params[:organization][:enable_child_based_requests] == "false"
      params[:organization][:enable_individual_requests] = false
    end

    if params[:organization][:enable_quantity_based_requests] == "false"
      params[:organization][:enable_quantity_based_requests] = false
    end

    params
  end

  def user_update_redirect_path
    if current_user.has_cached_role?(Role::SUPER_ADMIN)
      admin_organization_path(current_organization.id)
    else
      organization_path
    end
  end
end
