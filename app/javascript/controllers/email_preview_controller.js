import { Controller } from "@hotwired/stimulus"

/*
 * EmailPreviewController expands an inline preview of an email sent on the
 * bank's behalf, on the organization settings form. The server renders the
 * whole email with example values; for the customizable emails it also sends
 * the current (possibly unsaved) contents of the email's rich text field. The
 * email is shown in an iframe so its styles stay separate from the page's.
 */
export default class extends Controller {
  static targets = ["button", "label", "output", "frame"]
  static values = {
    url: String,
    emailType: String,
    fieldName: String
  }

  connect() {
    this.closedLabel = this.labelTarget.textContent
  }

  toggle() {
    if (this.isOpen) {
      this.close()
    } else {
      this.open()
    }
  }

  async open() {
    this.isOpen = true
    this.buttonTarget.disabled = true
    this.labelTarget.textContent = "Loading preview..."

    try {
      const body = new FormData()
      body.append("email_type", this.emailTypeValue)
      body.append("email_text", this.emailText())

      const response = await fetch(this.urlValue, {
        method: "POST",
        headers: {
          "X-CSRF-Token": this.csrfToken(),
          "X-Requested-With": "XMLHttpRequest",
          "Accept": "text/html"
        },
        body: body,
        credentials: "same-origin"
      })
      if (!response.ok) throw new Error(`HTTP ${response.status}`)

      this.outputTarget.innerHTML = await response.text()
      this.labelTarget.textContent = "Hide preview"
    } catch (error) {
      console.error(`EmailPreviewController: ${error}`)
      this.outputTarget.innerHTML =
        '<div class="alert alert-warning mb-0">Sorry, the preview could not be loaded.</div>'
      this.labelTarget.textContent = "Hide preview"
    } finally {
      this.outputTarget.classList.remove("d-none")
      this.buttonTarget.disabled = false
    }
  }

  close() {
    this.isOpen = false
    this.outputTarget.classList.add("d-none")
    this.outputTarget.innerHTML = ""
    this.labelTarget.textContent = this.closedLabel
  }

  // Grow the iframe to fit the email so the page, not the iframe, scrolls.
  resize() {
    if (!this.hasFrameTarget) return

    const frame = this.frameTarget
    const doc = frame.contentDocument
    if (!doc) return

    // The email layout sets height: 100% on <html>, so collapse the frame
    // first to measure the content rather than the frame.
    const fit = () => {
      frame.style.height = "0px"
      frame.style.height = `${doc.documentElement.scrollHeight}px`
    }
    fit()
    // Web fonts used by the email can change its height once they load.
    doc.fonts?.ready.then(fit)
  }

  emailText() {
    if (!this.fieldNameValue) return ""

    const form = this.element.closest("form") || document
    const field = form.querySelector(`input[name="${this.fieldNameValue}"]`)
    return field ? field.value : ""
  }

  csrfToken() {
    const meta = document.querySelector("meta[name='csrf-token']")
    return meta ? meta.content : ""
  }
}
