# frozen_String_literal: true

class PartnerUsersController < ApplicationController
  before_action :authorize_admin
  before_action :set_partner, only: %i[index lookup create destroy resend_invitation]

  def index
    @users = @partner.users
    @user = User.new(name: "")
  end

  def lookup
    user = User.find_by("LOWER(email) = ?", params[:email].to_s.downcase)
    render json: {exists: user.present?, has_name: user&.name.present?}
  end

  def create
    @user = UserInviteService.invite(
      email: user_params[:email],
      name: user_params[:name],
      phone_number: user_params[:phone_number],
      roles: [Role::PARTNER],
      resource: @partner
    )
    if @user.valid?
      redirect_back_or_to("/", notice: "#{@user.name} has been invited. Invitation email sent to #{@user.email}")
    else
      flash.now[:alert] = "Invitation failed. Check the form for errors."
      @users = @partner.users
      render :index
    end
  rescue => e
    flash[:error] = e.message
    redirect_to partner_users_path(@partner)
  end

  def destroy
    user = User.find(params[:id])

    if user.remove_role(Role::PARTNER, @partner)
      redirect_back_or_to("/", notice: "Access to #{@partner.name} has been revoked for #{user.display_name}.")
    else
      redirect_back_or_to("/", alert: "Invitation failed. Check the form for errors.")
    end
  end

  def resend_invitation
    user = User.find(params[:id])

    if user.invitation_accepted_at.nil?
      user.invite!
    else
      user.errors.add(:base, "User has already accepted invitation.")
    end

    if user.errors.none?
      redirect_back_or_to("/", notice: "Invitation email sent to #{user.email}")
    else
      redirect_back_or_to("/", alert: user.errors.full_messages.to_sentence)
    end
  end

  def reset_password
    user = User.find(params[:id])

    user.send_reset_password_instructions
    redirect_back_or_to(root_path, notice: "Password e-mail sent!")
  end

  private

  def set_partner
    @partner = current_organization.partners.find(params[:partner_id])
  end

  def user_params
    params.require(:user).permit(:email, :name, :phone_number)
  end
end
