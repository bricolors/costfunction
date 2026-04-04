
const fs = require('fs');
const path = require('path');

async function extractPdfText(pdfPath) {
  // pdfjs-dist (legacy/node compatible)
  const pdfjsLib = require('pdfjs-dist/legacy/build/pdf.js');
  
  const data = new Uint8Array(fs.readFileSync(pdfPath));
  const loadingTask = pdfjsLib.getDocument({ data });
  const pdfDoc = await loadingTask.promise;
  
  let fullText = '';
  for (let i = 1; i <= pdfDoc.numPages; i++) {
    const page = await pdfDoc.getPage(i);
    const textContent = await page.getTextContent();
    const pageText = textContent.items.map(item => item.str).join(' ');
    fullText += `\n--- Page ${i} ---\n${pageText}\n`;
  }
  return fullText;
}

extractPdfText('C:\\antigravityworks\\costfunction\\축제 전 개발기획서.pdf')
  .then(text => {
    console.log(text);
  })
  .catch(err => {
    console.error('Error:', err.message);
    console.error(err.stack);
  });
