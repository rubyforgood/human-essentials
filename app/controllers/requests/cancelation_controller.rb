module Requests
  class CancelationController < ApplicationController
    def new
      @request = Request.find(params[:request_id])
    end

    def create
      svc = RequestDestroyService.new(request_id: params[:request_id], reason: cancelation_params[:reason])

      svc.call

      if svc.errors.none?
        flash[:notice] = "Request #{params[:request_id]} has been removed!"
        redirect_to requests_path
      else
        errors = svc.errors.full_messages.join(", ")
        flash[:error] = "Request #{params[:request_id]} could not be removed because #{errors}"
        redirect_to new_request_cancelation_path(request_id: params[:request_id])
      end
    end

    # Renders the email the partner will get, with the reason typed so far.
    def preview
      request = current_organization.requests.find(params[:request_id])
      request.discard_reason = params[:email_text].to_s.strip.presence

      email = RequestMailer.request_cancel_partner_notification(request: request).message
      note = "This is the email we will send when you cancel this request. It updates as you type the reason."
      note = "This partner is deactivated, so this email will not be sent." if request.partner.deactivated?
      render partial: "shared/email_preview", locals: {email: email, note: note}
    end

    private

    def cancelation_params
      params.require(:cancelation).permit(:reason)
    end
  end
end
