import mongoose from 'mongoose';

const contactSchema = new mongoose.Schema(
  {
    owner: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    contactUser: { type: mongoose.Schema.Types.ObjectId, ref: 'User', required: true },
    nickname: { type: String, default: '' },
    relationship: { type: String, default: '' },
    rule: { type: String, default: '' },
  },
  { timestamps: true },
);
contactSchema.index({ owner: 1, contactUser: 1 }, { unique: true });

export const Contact = mongoose.model('Contact', contactSchema);
