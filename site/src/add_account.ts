// Adds an account by hand: the first one of a new service, or one for tests.
// The password comes on the standard input, never on the command line.
//   echo 'password' | node src/add_account.ts address
import { text } from 'node:stream/consumers'
// @ts-ignore: the module of the pages, so that the password never gets further.
import { newCredentials, randomBytes } from '../web/vault.js'
import { Accounts } from './accounts.ts'
import { credentials, email } from './call.ts'
import { readConfig } from './config.ts'
import { openDatabase } from './database.ts'

const password = (await text(process.stdin)).replace(/\r?\n$/, '')
if (password.length < 10) throw new Error('10 caractères au moins pour le mot de passe.')
const db = openDatabase(readConfig(process.env).dataPath)
const given = await newCredentials(password, randomBytes(32))
await new Accounts(db).create(email({ email: process.argv[2] }), credentials(given))
db.close()
console.log('Compte ajouté.')
