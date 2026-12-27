import mongoose from 'mongoose';

const noteSchema = new mongoose.Schema(
  {
    call: { type: mongoose.Schema.Types.ObjectId, ref: 'Call', required: true, unique: true },
    owner: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true, index: true },
    callerName: { type: String, required: true },
    summary: { type: String, required: true },
    reason: { type: String, default: '' },
    urgency: { type: String, enum: ['low', 'normal', 'high'], default: 'normal' },
    actionItems: { type: [String], default: [] },
    callbackTime: { type: String, default: '' },
    transcript: [{ _id: false, speaker: String, text: String }],
  },
  { timestamps: true },
);

export const Note = mongoose.model('Note', noteSchema);
