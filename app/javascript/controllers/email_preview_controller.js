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
  }

  disconnect() {
    clearTimeout(this.refreshTimer)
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

    await this.load()

    this.labelTarget.textContent = this.hideLabelValue
    this.outputTarget.classList.remove("d-none")
    this.buttonTarget.disabled = false
  }

  close() {
    this.isOpen = false
    clearTimeout(this.refreshTimer)
    this.outputTarget.classList.add("d-none")
    this.outputTarget.innerHTML = ""
    this.labelTarget.textContent = this.closedLabel
  }

  // Listens for "input" (plain inputs) and "trix-change" (rich text editors,
  // once they have updated their hidden input) anywhere on the page.
  fieldChanged(event) {
    if (!this.isOpen) return

    const field = this.field()
    const target = event.target
    const isTextField = field && (target === field || target.inputElement === field)
    const isSetting = this.settingNamesValue.includes(target.name)
    if (!isTextField && !isSetting) return

    clearTimeout(this.refreshTimer)
    this.refreshTimer = setTimeout(() => this.load(), REFRESH_DELAY_MS)
  }

  // Fetch the preview and show it. Only the newest fetch is shown, so a slow
  // response, or a slow failure, never replaces a newer preview. If a fetch
  // fails while an email is already shown, keep showing it.
  async load() {
    const fetchNumber = ++this.fetchCount
    const isCurrent = () => fetchNumber === this.fetchCount && this.isOpen
    let html
    try {
      html = await this.fetchPreview()
    } catch (error) {
      console.error(`EmailPreviewController: ${error}`)
      if (isCurrent() && !this.hasFrameTarget) {
        this.outputTarget.innerHTML =
          '<div class="alert alert-warning mb-0">Sorry, the preview could not be loaded.</div>'
      }
      return
    }
    if (isCurrent()) this.show(html)
  }

  // Show a fetched preview. When an email is already shown, swap in the new
  // one but keep the frame and its height, so the page doesn't jump.
  show(html) {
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
  }

  async fetchPreview() {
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

    return response.text()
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
