import { Controller } from "@hotwired/stimulus"

// How long typing must pause before an open preview is fetched again.
const REFRESH_DELAY_MS = 300

/*
 * EmailPreviewController expands an inline preview of an email sent on the
 * bank's behalf. The server renders the whole email; when the email uses text
 * the bank writes or settings on the page, it also sends the current (possibly
 * unsaved) values of those form fields, and refreshes the open preview as the
 * bank changes them. The email is shown in an iframe so its styles stay
 * separate from the page's.
 */
export default class extends Controller {
  static targets = ["button", "label", "output", "frame"]
  static values = {
    url: String,
    emailType: String,
    fieldName: String,
    settingNames: Array,
    hideLabel: String
  }

  connect() {
    this.closedLabel = this.labelTarget.textContent
    this.fetchCount = 0
    if (this.watchesFields()) {
      this.fieldChanged = this.fieldChanged.bind(this)
      // Plain inputs fire "input"; the rich text (Trix) editors fire
      // "trix-change" once they have updated their hidden input.
      document.addEventListener("input", this.fieldChanged)
      document.addEventListener("trix-change", this.fieldChanged)
    }
  }

  disconnect() {
    clearTimeout(this.refreshTimer)
    if (this.watchesFields()) {
      document.removeEventListener("input", this.fieldChanged)
      document.removeEventListener("trix-change", this.fieldChanged)
    }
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
      const html = await this.fetchPreview()
      if (html !== null) this.outputTarget.innerHTML = html
    } catch (error) {
      console.error(`EmailPreviewController: ${error}`)
      this.outputTarget.innerHTML =
        '<div class="alert alert-warning mb-0">Sorry, the preview could not be loaded.</div>'
    } finally {
      this.labelTarget.textContent = this.hideLabelValue
      this.outputTarget.classList.remove("d-none")
      this.buttonTarget.disabled = false
    }
  }

  close() {
    this.isOpen = false
    clearTimeout(this.refreshTimer)
    this.outputTarget.classList.add("d-none")
    this.outputTarget.innerHTML = ""
    this.labelTarget.textContent = this.closedLabel
  }

  fieldChanged(event) {
    if (!this.isOpen) return

    const field = this.field()
    const target = event.target
    const isTextField = field && (target === field || target.inputElement === field)
    const isSetting = this.settingNamesValue.includes(target.name)
    if (!isTextField && !isSetting) return

    clearTimeout(this.refreshTimer)
    this.refreshTimer = setTimeout(() => this.refresh(), REFRESH_DELAY_MS)
  }

  // Fetch the preview again and swap in the new email, keeping the frame and
  // its height so the page doesn't jump. On failure, keep the last preview.
  async refresh() {
    try {
      const html = await this.fetchPreview()
      if (html === null || !this.isOpen) return

      const fresh = document.createElement("template")
      fresh.innerHTML = html
      const freshFrame = fresh.content.querySelector("iframe")
      const freshHeader = fresh.content.querySelector(".card-header")
      const header = this.outputTarget.querySelector(".card-header")

      if (this.hasFrameTarget && freshFrame && header && freshHeader) {
        header.replaceWith(freshHeader)
        this.frameTarget.srcdoc = freshFrame.getAttribute("srcdoc")
      } else {
        this.outputTarget.innerHTML = html
      }
    } catch (error) {
      console.error(`EmailPreviewController: ${error}`)
    }
  }

  // Returns the preview's HTML, or null if a newer fetch has started since,
  // so a slow response never replaces a newer one.
  async fetchPreview() {
    const fetchNumber = ++this.fetchCount
    const body = new FormData()
    body.append("email_type", this.emailTypeValue)
    body.append("email_text", this.emailText())
    // FormData gives each setting's value as the form would submit it: only
    // the checked radio button, the selected option, and so on.
    if (this.settingNamesValue.length > 0 && this.form()) {
      const formData = new FormData(this.form())
      for (const name of this.settingNamesValue) {
        for (const value of formData.getAll(name)) body.append(name, value)
      }
    }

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

    const html = await response.text()
    return fetchNumber === this.fetchCount ? html : null
  }

  // Grow the iframe to fit the email so the page, not the iframe, scrolls.
  resize() {
    if (!this.hasFrameTarget) return

    const frame = this.frameTarget
    const doc = frame.contentDocument
    if (!doc) return

    // The email layout sets height: 100% on <html>, so collapse the frame
    // first to measure the content rather than the frame. Hold the output's
    // height meanwhile: if the page got shorter, even for that moment, the
    // browser would pull the scroll position up and the page would jump.
    const output = this.outputTarget
    const fit = () => {
      output.style.minHeight = `${output.offsetHeight}px`
      frame.style.height = "0px"
      frame.style.height = `${doc.documentElement.scrollHeight}px`
      output.style.minHeight = ""
    }
    fit()
    // Web fonts used by the email can change its height once they load.
    doc.fonts?.ready.then(fit)
  }

  watchesFields() {
    return Boolean(this.fieldNameValue) || this.settingNamesValue.length > 0
  }

  form() {
    return this.element.closest("form")
  }

  field() {
    if (!this.fieldNameValue) return null

    return (this.form() || document).querySelector(`[name="${this.fieldNameValue}"]`)
  }

  emailText() {
    const field = this.field()
    return field ? field.value : ""
  }

  csrfToken() {
    const meta = document.querySelector("meta[name='csrf-token']")
    return meta ? meta.content : ""
  }
}
