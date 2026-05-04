const { exec } = require("child_process");

function runHermes(prompt) {
  return new Promise((resolve, reject) => {

    const command = `wsl hermes chat '${prompt.replace(/'/g, "")}'`;

    exec(command, { maxBuffer: 1024 * 1024 }, (error, stdout, stderr) => {
      if (error) {
        reject(stderr || error.message);
      } else {
        resolve(stdout);
      }
    });

  });
}

module.exports = { runHermes };