RSpec.describe 'Requests', type: :request do
  let(:organization) { create(:organization) }
  let(:user) { create(:user, organization: organization) }

  context 'When signed' do
    before { sign_in(user) }

    describe "GET #index" do
      subject do
        get requests_path(format: response_format)
        response
      end

      context "html" do
        let(:response_format) { 'html' }

        it { is_expected.to be_successful }
      end

      context "csv" do
        let(:response_format) { 'csv' }

        it { is_expected.to be_successful }

        context 'when exporting as CSV' do
          it "exports only the cancelled requests CSV when 'Filter by Status' is 'Cancelled'" do
            create(:request, :started)
            create(:request, :cancelled)

            get requests_path(format: :csv, params: {filters: { by_status: :cancelled}})

            csv = CSV.parse(response.body, headers: true)

            expect(csv.count).to eq(1)
            expect(csv.first["Status"]).to eq("Cancelled")
          end
        end
      end

      it "shows print unfulfilled picklists button with correct quantity, including cancelled requests" do
        create(:request, :pending)
        create(:request, :started)
        create(:request, :fulfilled)
        create(:request, :cancelled)

        get requests_path

        expect(response.body).to include('Print Unfulfilled Picklists (2)')
        expect(response.body).to match(%r{<span class="badge badge-danger bg-danger">\s*Cancelled\s*</span>})
      end

      context "when filtering by Cancelled" do
        it "constrains the list for cancelled requests only" do
          create(:request, :started, comments: "Need more supplies")
          create(:request, :pending, comments: "Awaiting for confirmation")
          create(:request, :cancelled, comments: 'Not necessary anymore')

          get requests_path, params: {filters: {by_status: :cancelled}}

          expect(response.body).to include("Not necessary anymore")
          expect(response.body).not_to include("Need more supplies")
          expect(response.body).not_to include("Awaiting for confirmation")
        end

        it 'does not display the Cancel button' do
          cancelled_request = create(:request, :cancelled)

          get requests_path, params: {filters: {by_status: :cancelled}}

          page = Nokogiri::HTML(response.body)

          cancelled_request_cancel_button = page.at_css("form[action='/requests/#{cancelled_request.id}/cancelation/new']")
          expect(cancelled_request_cancel_button).to be_nil
        end
      end

      context "when there is a filter applied" do
        it "shows only filtered requests, print unfulfilled picklists button with correct quantity" do
          create(:request, :started, comments: "Started request - should appear")
          create(:request, :pending, comments: "Pending request - should not appear")
          create(:request, :cancelled, comments: 'Cancelled request - a comment')

          get requests_path({ filters: { by_status: :started} })

          expect(response.body).to include("Print Unfulfilled Picklists (1)")
          expect(response.body).to include("Started request - should appear")
          expect(response.body).not_to include("Pending request - should not appear")
          expect(response.body).not_to include("Cancelled request - a comment")
        end
      end
    end

    describe 'GET #show' do
      context 'When the request exists' do
        let(:request) { create(:request, organization: organization) }

        it 'responds with success' do
          get request_path(request)

          expect(response).to have_http_status(:ok)
        end
      end

      context 'When the request does not exist' do
        it 'responds with not found' do
          get request_path(id: 1)

          expect(response).to have_http_status(:not_found)
        end
      end

      context 'When the request belongs to another organization' do
        let(:other_organization) { create(:organization) }
        let(:other_request) { create(:request, organization: other_organization) }

        it 'responds with not found' do
          get request_path(other_request)

          expect(response).to have_http_status(:not_found)
        end
      end

      context 'When organization has a default storage location' do
        let(:storage_location) { create(:storage_location, organization: organization) }
        let(:request) do
          organization.update!(default_storage_location: storage_location.id)
          create(:request, organization: organization)
        end

        it 'shows the column Default storage location inventory' do
          get request_path(request)

          expect(response.body).to include('Default storage location inventory')
        end
      end

      context 'When partner has a default storage location' do
        let(:storage_location) { create(:storage_location) }
        let(:request) { create(:request, partner: create(:partner, default_storage_location_id: storage_location.id)) }
        it 'shows the column Default storage location inventory' do
          get request_path(request)

          expect(response.body).to include('Default storage location inventory')
        end
      end

      context 'When neither partner nor organization has a default storage location' do
        let(:request) { create(:request, organization: organization) }
        it 'does not show the column Default storage location inventory' do
          get request_path(request)

          expect(response.body).not_to include('Default storage location inventory')
        end
      end

      it 'shows a units column and custom unit if any item has custom units' do
        item = create(:item, name: "Item", organization: organization)
        request = create(:request, organization: organization)
        create(:item_unit, item: item, name: "Pack")
        create(:item_request, request: request, request_unit: "Pack", item: item)

        get request_path(request)

        expect(response.body).to include('Units (if applicable)')
        expect(response.body).to include('<td>Packs</td>')
      end

      it 'does not show a units column or any unit if no items have custom units' do
        item = create(:item, name: "Item", organization: organization)
        request = create(:request, organization: organization)
        create(:item_unit, item: item, name: "Pack")
        create(:item_request, request: request, request_unit: nil, item: item)

        get request_path(request)

        expect(response.body).to_not include('Units (if applicable)')
        expect(response.body).to_not include('<td>Packs</td>')
      end

      context 'when the request has a Fulfilled status' do
        it 'does not display the Cancel button' do
          fulfilled_request = create(:request, :fulfilled)

          get requests_path(fulfilled_request)

          page = Nokogiri::HTML(response.body)
          cancel_button = page.at_css('button[data-disable-with="Please wait..."], input[value="Cancel"]')

          expect(cancel_button).not_to be_present
        end
      end

      context 'when the request has a cancelled status' do
        it 'does not display the Cancel and Fulfill request buttons' do
          cancelled_request = create(:request, :cancelled, organization:)

          get request_path(cancelled_request)

          page = Nokogiri::HTML(response.body)

          cancel_button = page.at_css("form[action='/requests/#{cancelled_request.id}/cancelation/new']")
          fulfill_button = page.at_css("form[action='/requests/#{cancelled_request.id}/start']")
          expect(cancel_button).to be_nil
          expect(fulfill_button).to be_nil

          print_link = page.at_css("a[href='/requests/#{cancelled_request.id}/print_picklist']")
          expect(print_link).to be_present
        end
      end
    end

    describe 'POST #start' do
      context 'When request exists' do
        let(:request) { create(:request, organization: organization) }

        it 'changes the request status from pending to started' do
          expect do
            post start_request_path(request)
            request.reload
          end.to change(request, :status).from('pending').to('started')
        end

        it 'redirects to new_distribution_path and flashes a notice', :aggregate_failures do
          post start_request_path(request)

          expect(flash[:notice]).to eq('Request started')
          expect(response).to redirect_to(new_distribution_path(request_id: request.id))
        end
      end

      context 'When the request does not exist' do
        it 'responds with not found' do
          post start_request_path(1)

          expect(response).to have_http_status(:not_found)
        end
      end

      context 'When the request belongs to another organization' do
        let(:other_organization) { create(:organization) }
        let(:other_request) { create(:request, organization: other_organization) }

        it 'responds with not found and does not change status' do
          expect do
            post start_request_path(other_request)
          end.not_to change { other_request.reload.status }

          expect(response).to have_http_status(:not_found)
        end
      end
    end

    describe 'POST #create for cancelation' do
      let(:request) { create(:request, organization: organization) }

      context 'when a cancellation reason is given' do
        it 'cancels the request and redirects to the index', :aggregate_failures do
          expect do
            post request_cancelation_path(request_id: request.id), params: { cancelation: { reason: 'Partner closed for the season' } }
          end.to change { request.reload.status }.from('pending').to('cancelled')

          expect(request.reload.discard_reason).to eq('Partner closed for the season')
          expect(flash[:notice]).to eq("Request #{request.id} has been removed!")
          expect(response).to redirect_to(requests_path)
        end
      end

      context 'when the cancellation reason is blank' do
        it 'does not cancel the request and redirects back with an error', :aggregate_failures do
          expect do
            post request_cancelation_path(request_id: request.id), params: { cancelation: { reason: '' } }
          end.not_to change { request.reload.status }

          expect(request.reload.discarded?).to be false
          expect(flash[:error]).to eq("Request #{request.id} could not be removed because a cancellation reason is required")
          expect(response).to redirect_to(new_request_cancelation_path(request_id: request.id))
        end
      end
    end

    describe 'POST #preview for cancelation' do
      let(:partner) { create(:partner, organization: organization, name: 'Sunny Side Shelter') }
      let(:item) { create(:item, organization: organization, name: 'Kids (Size 3)') }
      let(:request) do
        create(:request, organization: organization, partner: partner,
          request_items: [{ 'item_id' => item.id, 'quantity' => 25 }])
      end
      let(:preview) { Nokogiri::HTML(response.body) }
      let(:email_html) { Nokogiri::HTML(preview.at_css('iframe')['srcdoc']) }

      subject { post preview_request_cancelation_path(request_id: request.id), params: { email_text: 'Out of stock this month' } }

      it 'renders the email to the partner with the unsaved reason and the request\'s items', :aggregate_failures do
        subject

        expect(response).to be_successful
        expect(preview.text).to include("Your essentials request (##{request.id}) has been canceled.")
        expect(preview.text).to include(partner.email)
        expect(preview.text).to include('It updates as you type the reason')
        expect(email_html.text).to include('Hello there, Sunny Side Shelter')
        expect(email_html.text).to include('Out of stock this month')
        expect(email_html.text).to include('25 x Kids (Size 3)')
      end

      it 'does not cancel the request or save the reason' do
        expect { subject }.not_to change { request.reload.attributes }
      end

      context 'when the partner is deactivated' do
        let(:partner) { create(:partner, :deactivated, organization: organization) }

        it 'says the email will not be sent' do
          subject
          expect(preview.text).to include('This partner is deactivated, so this email will not be sent.')
        end
      end

      context 'when the request belongs to another organization' do
        let(:request) { create(:request, organization: create(:organization)) }

        it 'is not found' do
          subject
          expect(response).to have_http_status(:not_found)
        end
      end
    end
  end
end
