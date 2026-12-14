const copyCommand = document.querySelector('[data-copy-command]');
const apiCommand = document.getElementById('tech-api-command');

if (copyCommand && apiCommand && navigator.clipboard) {
  copyCommand.hidden = false;
  copyCommand.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(apiCommand.textContent);
      copyCommand.textContent = copyCommand.dataset.copied;
    } catch {
      const selection = window.getSelection();
      selection?.selectAllChildren(apiCommand);
    }
  });
}
